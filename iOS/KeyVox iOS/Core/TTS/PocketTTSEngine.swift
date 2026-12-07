import Foundation
import KeyVoxLinguistics
import KeyVoxTTS

final class PocketTTSEngine: TTSEngine {
    private let assetLayoutProvider: () -> KeyVoxTTSAssetLayout?
    private let sharedModelInstalledProvider: () -> Bool
    private let runtimeFactory: (KeyVoxTTSAssetLayout) -> any PocketTTSEngineRuntime
    private var runtime: (any PocketTTSEngineRuntime)?
    private var isRuntimePrepared = false
    private var loadedRootDirectoryURL: URL?
    private var loadedAssetFingerprint: String?

    private let fileManager: FileManager

    var isPreparedForSynthesis: Bool {
        runtime != nil && isRuntimePrepared
    }

    var synthesisKeepsSpeedInBackground: Bool {
        runtime?.synthesisKeepsSpeedInBackground ?? false
    }
    
    init(
        fileManager: FileManager = .default,
        linguisticAnalyzer: any LinguisticAnalyzing = TextLinguistics.provider,
        assetLayoutProvider: (() -> KeyVoxTTSAssetLayout?)? = nil,
        sharedModelInstalledProvider: (() -> Bool)? = nil,
        runtimeFactory: ((KeyVoxTTSAssetLayout) -> any PocketTTSEngineRuntime)? = nil
    ) {
        self.fileManager = fileManager
        let assetLocator = PocketTTSAssetLocator(fileManager: fileManager)
        self.assetLayoutProvider = assetLayoutProvider ?? { assetLocator.assetLayout() }
        self.sharedModelInstalledProvider = sharedModelInstalledProvider ?? { assetLocator.isSharedModelInstalled() }
        self.runtimeFactory = runtimeFactory ?? { assetLayout in
            InProcessPocketTTSEngineRuntime(
                assetLayout: assetLayout,
                linguisticAnalyzer: linguisticAnalyzer
            )
        }
    }

    /// Prepares the runtime for a request. A runtime that fell back during an earlier request is
    /// let go first, so one failure of its preferred synthesis does not last past that request.
    func prepareIfNeeded() async throws {
        if runtime?.hasFallenBack == true {
            Self.log("Letting go of the PocketTTS runtime that fell back.")
            unloadIfNeeded()
        }
        let wasPrepared = isPreparedForSynthesis
        let startTime = CFAbsoluteTimeGetCurrent()
        Self.log("PocketTTS model prepare begin warmStart=\(wasPrepared).")
        let runtime = try runtimeForInstalledAssets()
        try await runtime.prepareIfNeeded()
        isRuntimePrepared = true
        Self.log(
            "PocketTTS model prepare end warmStart=\(wasPrepared) durationSeconds=\(String(format: "%.3f", CFAbsoluteTimeGetCurrent() - startTime))."
        )
    }

    func prewarmVoiceIfNeeded(voiceID: String) async throws {
        let runtime = try runtimeForInstalledAssets()
        let voice = try Self.voice(for: voiceID)

        Self.log("Prewarming PocketTTS voice \(voiceID).")
        try await runtime.prepareVoiceIfNeeded(voice)
        isRuntimePrepared = true
        Self.log("Prewarmed PocketTTS voice \(voiceID).")
    }

    func prewarmOutsideApp(voiceID: String) async throws -> Bool {
        let runtime = try runtimeForInstalledAssets()
        let voice = try Self.voice(for: voiceID)

        guard await runtime.prewarmOutsideApp(voice) else { return false }
        isRuntimePrepared = true
        Self.log("Prewarmed PocketTTS voice \(voiceID) outside the app.")
        return true
    }

    func unloadIfNeeded() {
        guard runtime != nil else { return }
        Self.log("PocketTTS model unload begin.")
        runtime = nil
        isRuntimePrepared = false
        loadedRootDirectoryURL = nil
        loadedAssetFingerprint = nil
        Self.log("PocketTTS model unload end.")
    }

    func prepareForForegroundSynthesis() async {
        guard let runtime, isRuntimePrepared else { return }
        await runtime.setPreferredComputeMode(.foreground)
        Self.log("Set PocketTTS to foreground synthesis mode.")
    }

    func prepareForBackgroundContinuation() async {
        guard let runtime, isRuntimePrepared else { return }
        await runtime.setPreferredComputeMode(.backgroundSafe)
        Self.log("Set PocketTTS to background-safe synthesis mode.")
    }

    func requestForegroundSynthesisImmediately() {
        guard let runtime, isRuntimePrepared else { return }
        runtime.requestPreferredComputeMode(.foreground)
        Self.log("Requested immediate foreground synthesis mode.")
    }

    func requestBackgroundContinuationImmediately() {
        guard let runtime, isRuntimePrepared else { return }
        runtime.requestPreferredComputeMode(.backgroundSafe)
        Self.log("Requested immediate background-safe synthesis mode.")
    }

    func makeAudioStream(
        for text: String,
        voiceID: String,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        Self.log("Creating audio stream for voice \(voiceID).")
        let runtime = try runtimeForInstalledAssets()
        let voice = try Self.voice(for: voiceID)

        return try await runtime.synthesizeStreaming(
            text: text,
            voice: voice,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: onBackgroundSpeedLost
        )
    }

    private static func voice(for voiceID: String) throws -> KeyVoxTTSVoice {
        guard let voice = KeyVoxTTSVoice(rawValue: voiceID) else {
            throw KeyVoxTTSError.invalidVoice(String(localized: "KeyVox Speak voice \(voiceID) is not supported.", comment: "Error shown when a KeyVox Speak voice cannot be used. KeyVox Speak is a brand name and stays in English. The placeholder is the voice identifier."))
        }
        return voice
    }

    private func runtimeForInstalledAssets() throws -> any PocketTTSEngineRuntime {
        guard sharedModelInstalledProvider(),
              let assetLayout = assetLayoutProvider() else {
            Self.log("Runtime request failed because assets are not installed.")
            throw KeyVoxTTSError.missingAsset(String(localized: "KeyVox Speak engine is not installed.", comment: "Error shown when KeyVox Speak is used before its engine is installed. KeyVox Speak is a brand name and stays in English."))
        }

        let currentFingerprint = computeAssetFingerprint(for: assetLayout)
        let needsRecreate = runtime == nil || 
                           loadedRootDirectoryURL != assetLayout.rootDirectoryURL ||
                           loadedAssetFingerprint != currentFingerprint
        
        if needsRecreate {
            Self.log("Creating runtime for installed assets at \(assetLayout.rootDirectoryURL.path).")
            runtime = runtimeFactory(assetLayout)
            isRuntimePrepared = false
            loadedRootDirectoryURL = assetLayout.rootDirectoryURL
            loadedAssetFingerprint = currentFingerprint
        }
        return runtime!
    }
    
    private func computeAssetFingerprint(for assetLayout: KeyVoxTTSAssetLayout) -> String {
        var components: [String] = []
        
        components.append(assetLayout.rootDirectoryURL.path)
        
        if let attrs = try? fileManager.attributesOfItem(atPath: assetLayout.modelDirectoryURL.path),
           let modDate = attrs[.modificationDate] as? Date {
            components.append(String(modDate.timeIntervalSince1970))
        }
        
        if let attrs = try? fileManager.attributesOfItem(atPath: assetLayout.constantsDirectoryURL.path),
           let modDate = attrs[.modificationDate] as? Date {
            components.append(String(modDate.timeIntervalSince1970))
        }
        
        if let attrs = try? fileManager.attributesOfItem(atPath: assetLayout.voiceDirectoryURL.path),
           let modDate = attrs[.modificationDate] as? Date {
            components.append(String(modDate.timeIntervalSince1970))
        }
        
        return components.joined(separator: "|")
    }

    private static func log(_ message: String) {
        #if DEBUG
        NSLog("[PocketTTSEngine] %@", message)
        #endif
    }
}
