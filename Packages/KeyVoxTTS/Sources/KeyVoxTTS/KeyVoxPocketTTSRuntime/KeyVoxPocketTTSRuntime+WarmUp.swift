@preconcurrency import CoreML
import Foundation

extension KeyVoxPocketTTSRuntime {
    private static let warmUpText = "Ready."
    private static let warmUpFrameCount = 8

    /// Loads the models and the voice and makes a few throwaway frames, so the first request
    /// runs on models that have already run.
    public func warmUp(voice: KeyVoxTTSVoice) async throws {
        try await prepareIfNeeded()
        let warmUpStart = CFAbsoluteTimeGetCurrent()

        let constants = try constants()
        let models = try loadedModels()
        var transformerState = try loadVoiceSnapshot(
            for: voice,
            voiceConditioning: try loadVoiceConditioning(voice)
        )
        guard var mimiState = initialMimiState else {
            throw KeyVoxTTSError.missingAsset(NSLocalizedString("PocketTTS constants are not loaded.", bundle: .module, comment: "Error shown when reading copied text aloud fails: speech engine data was not loaded. PocketTTS and Mimi are technical engine names and stay in English."))
        }

        let tokenIDs = constants.tokenizer.encode(PocketTTSChunkPlanner.normalize(Self.warmUpText).text)
        models.transformer.prefill(
            embeddings: PocketTTSInferenceUtilities.embed(tokenIDs: tokenIDs, constants: constants),
            state: &transformerState
        )

        var randomNumberGenerator = SeededRandomNumberGenerator(seed: 0)
        var previousLatent = constants.beginningOfSequenceEmbedding

        for _ in 0..<Self.warmUpFrameCount {
            let step = models.transformer.generationStep(latent: previousLatent, state: &transformerState)
            let latent = try await PocketTTSFlowInference.decodeLatent(
                transformerOut: step.output,
                model: models.flowDecoderModel,
                randomNumberGenerator: &randomNumberGenerator,
                temperature: PocketTTSConstants.temperature
            )
            _ = try await PocketTTSMimiInference.decodeFrame(
                latent: latent,
                state: &mimiState,
                model: models.mimiDecoderModel
            )
            previousLatent = latent
        }

        Self.log("Warm-up finished in \(String(format: "%.3f", CFAbsoluteTimeGetCurrent() - warmUpStart))s")
    }
}
