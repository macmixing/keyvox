@preconcurrency import CoreML
import Foundation

extension KeyVoxPocketTTSRuntime {
    func validateAssetLayout() throws {
        let requiredModelNames = [
            PocketTTSConstants.ModelName.flowLMStep,
            PocketTTSConstants.ModelName.flowDecoder,
            PocketTTSConstants.ModelName.mimiDecoder,
        ]

        for modelName in requiredModelNames {
            let modelURL = assetLayout.compiledModelURL(named: modelName)
            guard FileManager.default.fileExists(atPath: modelURL.path) else {
                throw KeyVoxTTSError.missingModel(String(format: NSLocalizedString("PocketTTS model %@ is missing.", bundle: .module, comment: "Error shown when reading copied text aloud fails: a speech engine model is missing. %@ is a model file name and stays as written. PocketTTS and Mimi are technical engine names and stay in English."), modelName))
            }
        }

        guard FileManager.default.fileExists(atPath: assetLayout.constantsDirectoryURL.path) else {
            throw KeyVoxTTSError.invalidAssetLayout(NSLocalizedString("PocketTTS constants directory is missing.", bundle: .module, comment: "Error shown when reading copied text aloud fails: a speech engine folder is missing. PocketTTS and Mimi are technical engine names and stay in English."))
        }
    }

    func constants() throws -> PocketTTSConstantsBundle {
        guard let constantsBundle else {
            throw KeyVoxTTSError.missingAsset(NSLocalizedString("PocketTTS constants are not loaded.", bundle: .module, comment: "Error shown when reading copied text aloud fails: speech engine data was not loaded. PocketTTS and Mimi are technical engine names and stay in English."))
        }
        return constantsBundle
    }

    func loadVoiceConditioning(_ voice: KeyVoxTTSVoice) throws -> PocketTTSVoiceConditioning {
        if let cached = cachedVoices[voice] {
            return cached
        }

        let loaded = try PocketTTSAssetLoader.loadVoice(voice, from: assetLayout)
        cachedVoices[voice] = loaded
        return loaded
    }

    /// The transformer's state after reading the voice, kept so each voice is read only once.
    func loadVoiceSnapshot(
        for voice: KeyVoxTTSVoice,
        voiceConditioning: PocketTTSVoiceConditioning
    ) throws -> PocketTTSTransformer.State {
        if let cachedSnapshot = cachedVoiceSnapshots[voice] {
            Self.log("Reusing cached voice prefill for \(voice.rawValue).")
            return cachedSnapshot
        }

        var snapshot = PocketTTSTransformer.State()
        try loadedModels().transformer.prefill(embeddings: voiceConditioning.audioPrompt, state: &snapshot)
        cachedVoiceSnapshots[voice] = snapshot
        Self.log("Cached voice prefill for \(voice.rawValue).")
        return snapshot
    }

    /// Loads the models at the same time. They all run on the CPU: Core ML's GPU engine writes a
    /// copy of a model's weights to storage on every load.
    static func loadModelSet(from layout: KeyVoxTTSAssetLayout) async throws -> ModelSet {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        let start = CFAbsoluteTimeGetCurrent()

        async let transformer = loadTransformer(from: layout)
        async let flowDecoderModel = loadModel(PocketTTSConstants.ModelName.flowDecoder, from: layout, configuration: configuration)
        async let mimiDecoderModel = loadModel(PocketTTSConstants.ModelName.mimiDecoder, from: layout, configuration: configuration)

        let modelSet = ModelSet(
            transformer: try await transformer,
            flowDecoderModel: try await flowDecoderModel,
            mimiDecoderModel: try await mimiDecoderModel
        )
        log("Loaded models in \(String(format: "%.3f", CFAbsoluteTimeGetCurrent() - start))s")
        return modelSet
    }

    private static func loadTransformer(from layout: KeyVoxTTSAssetLayout) async throws -> PocketTTSTransformer {
        try PocketTTSTransformer(modelURL: layout.compiledModelURL(named: PocketTTSConstants.ModelName.flowLMStep))
    }

    private static func loadModel(
        _ name: String,
        from layout: KeyVoxTTSAssetLayout,
        configuration: MLModelConfiguration
    ) async throws -> MLModel {
        try MLModel(contentsOf: layout.compiledModelURL(named: name), configuration: configuration)
    }

    static func loadConstants(from layout: KeyVoxTTSAssetLayout) async throws -> PocketTTSConstantsBundle {
        try PocketTTSAssetLoader.loadConstants(from: layout)
    }

    static func loadInitialMimiState(from layout: KeyVoxTTSAssetLayout) async throws -> PocketTTSInferenceTypes.MimiState {
        try PocketTTSMimiInference.initialState(from: layout)
    }

    func loadedModels() throws -> ModelSet {
        guard let models else {
            throw KeyVoxTTSError.missingAsset(NSLocalizedString("PocketTTS constants are not loaded.", bundle: .module, comment: "Error shown when reading copied text aloud fails: speech engine data was not loaded. PocketTTS and Mimi are technical engine names and stay in English."))
        }
        return models
    }
}
