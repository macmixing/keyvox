@preconcurrency import CoreML
import Foundation
import KeyVoxLinguistics

public enum KeyVoxTTSComputeMode: Sendable {
    case foreground
    case backgroundSafe
}

public actor KeyVoxPocketTTSRuntime {
    struct ModelSet {
        let transformer: PocketTTSTransformer
        let flowDecoderModel: MLModel
        let mimiDecoderModel: MLModel
    }

    let assetLayout: KeyVoxTTSAssetLayout
    let linguisticAnalyzer: any LinguisticAnalyzing
    var models: ModelSet?
    var constantsBundle: PocketTTSConstantsBundle?
    var initialMimiState: PocketTTSInferenceTypes.MimiState?
    var cachedVoices: [KeyVoxTTSVoice: PocketTTSVoiceConditioning] = [:]
    var cachedVoiceSnapshots: [KeyVoxTTSVoice: PocketTTSTransformer.State] = [:]
    var preparationTask: Task<Void, Error>?
    nonisolated let computeModeController = ComputeModeController()

    public init(
        assetLayout: KeyVoxTTSAssetLayout,
        linguisticAnalyzer: any LinguisticAnalyzing = TextLinguistics.provider
    ) {
        self.assetLayout = assetLayout
        self.linguisticAnalyzer = linguisticAnalyzer
    }

    public func prepareIfNeeded() async throws {
        guard models == nil || constantsBundle == nil || initialMimiState == nil else {
            return
        }

        // Concurrent callers share one load instead of loading the models twice.
        if let preparationTask {
            try await preparationTask.value
            return
        }

        let task = Task {
            try await loadPreparedAssets()
        }
        preparationTask = task
        defer { preparationTask = nil }
        try await task.value
    }

    /// Loads the models, the constants, and the decoder's initial state at the same time.
    private func loadPreparedAssets() async throws {
        try validateAssetLayout()
        let layout = assetLayout
        let loadStart = CFAbsoluteTimeGetCurrent()

        async let loadedModels = Self.loadModelSet(from: layout)
        async let loadedConstants = Self.loadConstants(from: layout)
        async let loadedMimiState = Self.loadInitialMimiState(from: layout)

        let newModels = try await loadedModels
        let newConstants = try await loadedConstants
        let newMimiState = try await loadedMimiState

        models = newModels
        if constantsBundle == nil {
            constantsBundle = newConstants
        }
        if initialMimiState == nil {
            initialMimiState = newMimiState
        }
        Self.log(
            "Prepared PocketTTS assets in \(String(format: "%.3f", CFAbsoluteTimeGetCurrent() - loadStart))s"
        )
    }

    public func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async {
        computeModeController.setMode(mode)
        Self.log("Preferred compute mode set to \(mode.logName).")
    }

    public nonisolated func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) {
        computeModeController.setMode(mode)
        Self.log("Preferred compute mode requested immediately: \(mode.logName).")
    }

    public func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws {
        try await prepareIfNeeded()

        let voiceConditioning = try loadVoiceConditioning(voice)
        _ = try loadVoiceSnapshot(for: voice, voiceConditioning: voiceConditioning)
    }

    /// Streams the text's speech. `startingChunkIndex` skips the chunks before it, so a host can
    /// pick up a request where an earlier stream of the same text stopped; frames keep their
    /// indices in the whole text. The speech plays at the voice's `playbackGainDecibels` unless
    /// `playbackGainDecibels` gives another gain.
    public func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool = false,
        seed: UInt64? = nil,
        startingChunkIndex: Int = 0,
        playbackGainDecibels: Float? = nil
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        try await prepareIfNeeded()

        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            throw KeyVoxTTSError.inferenceFailure(NSLocalizedString("PocketTTS requires non-empty text.", bundle: .module, comment: "Error shown when reading copied text aloud fails: there was no text to read aloud. PocketTTS and Mimi are technical engine names and stay in English."))
        }
        Self.log("Starting synthesis for text length \(trimmedText.count) chars.")

        let constants = try constants()
        let linguisticAnalyzer = linguisticAnalyzer
        let planningStart = CFAbsoluteTimeGetCurrent()
        // Chunk planning runs on the CPU while the voice prefill runs on the models.
        let chunkPlanning = Task.detached(priority: .userInitiated) {
            let chunks = PocketTTSChunkPlanner.chunk(
                trimmedText,
                tokenizer: constants.tokenizer,
                fastModeEnabled: fastModeEnabled,
                linguisticAnalyzer: linguisticAnalyzer
            )
            return (chunks, CFAbsoluteTimeGetCurrent() - planningStart)
        }

        let voiceConditioning = try loadVoiceConditioning(voice)
        let voicePrefillStart = CFAbsoluteTimeGetCurrent()
        let voiceSnapshot: PocketTTSTransformer.State
        do {
            voiceSnapshot = try loadVoiceSnapshot(for: voice, voiceConditioning: voiceConditioning)
        } catch {
            chunkPlanning.cancel()
            throw error
        }
        let voicePrefillSeconds = CFAbsoluteTimeGetCurrent() - voicePrefillStart
        let (chunks, planningSeconds) = await chunkPlanning.value
        Self.log(
            "Voice prefill completed in \(String(format: "%.3f", voicePrefillSeconds))s; chunk planning completed in \(String(format: "%.3f", planningSeconds))s. Chunks: \(chunks.count)"
        )
        guard let initialMimiState else {
            throw KeyVoxTTSError.missingAsset(NSLocalizedString("PocketTTS constants are not loaded.", bundle: .module, comment: "Error shown when reading copied text aloud fails: speech engine data was not loaded. PocketTTS and Mimi are technical engine names and stay in English."))
        }
        let generator = try KeyVoxPocketTTSStreamGenerator(
            chunks: chunks,
            startingChunkIndex: startingChunkIndex,
            fastModeEnabled: fastModeEnabled,
            constants: constants,
            models: try loadedModels(),
            initialMimiState: initialMimiState,
            voiceSnapshot: voiceSnapshot,
            computeModeController: computeModeController,
            seed: seed ?? UInt64.random(in: 0...UInt64.max),
            outputGain: powf(10, (playbackGainDecibels ?? voice.playbackGainDecibels) / 20)
        )

        return AsyncThrowingStream { continuation in
            let task = Task {
                await generator.generate(into: continuation)
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    static func log(_ message: String) {
        #if DEBUG
        NSLog("[KeyVoxPocketTTSRuntime] %@", message)
        #endif
    }
}
