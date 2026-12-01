@preconcurrency import CoreML
import Foundation

extension KeyVoxPocketTTSRuntime {
    private static let warmUpText = "Ready."
    private static let warmUpFrameCount = 8
    /// The first frames pay for the models' first use and are left out of the measurement.
    private static let warmUpUnmeasuredFrameCount = 3

    /// Loads the models and the voice and makes a few throwaway frames, so the first request
    /// runs on hot models, and reports the steady per-frame cost it measured.
    public func warmUp(voice: KeyVoxTTSVoice) async throws -> KeyVoxTTSWarmUpResult {
        try await prepareIfNeeded()
        let warmUpStart = CFAbsoluteTimeGetCurrent()

        let constants = try constants()
        let models = try activeModelSet()
        var kvState = try await loadVoiceKVSnapshot(
            for: voice,
            voiceConditioning: try loadVoiceConditioning(voice),
            model: models.condStepModel
        )
        guard var mimiState = initialMimiState else {
            throw KeyVoxTTSError.missingAsset(NSLocalizedString("PocketTTS constants are not loaded.", bundle: .module, comment: "Error shown when reading copied text aloud fails: speech engine data was not loaded. PocketTTS and Mimi are technical engine names and stay in English."))
        }

        let tokenIDs = constants.tokenizer.encode(PocketTTSChunkPlanner.normalize(Self.warmUpText).text)
        try await PocketTTSKVCacheInference.prefillText(
            embeddings: PocketTTSInferenceUtilities.embed(tokenIDs: tokenIDs, constants: constants),
            state: &kvState,
            model: models.condStepModel
        )

        let beginningOfSequenceEmbedding = try PocketTTSInferenceUtilities.createBeginningOfSequenceEmbedding(
            constants.beginningOfSequenceEmbedding
        )
        var randomNumberGenerator = SeededRandomNumberGenerator(seed: 0)
        var sequence = try PocketTTSInferenceUtilities.createNaNSequence()
        var measuredStart = CFAbsoluteTimeGetCurrent()

        for frameIndex in 0..<Self.warmUpFrameCount {
            if frameIndex == Self.warmUpUnmeasuredFrameCount {
                measuredStart = CFAbsoluteTimeGetCurrent()
            }
            let step = try await PocketTTSKVCacheInference.generationStep(
                sequence: sequence,
                beginningOfSequenceEmbedding: beginningOfSequenceEmbedding,
                state: &kvState,
                model: models.flowLanguageModel
            )
            let latent = try await PocketTTSFlowInference.decodeLatent(
                transformerOut: step.transformerOut,
                model: models.flowDecoderModel,
                randomNumberGenerator: &randomNumberGenerator,
                temperature: PocketTTSConstants.temperature
            )
            _ = try await PocketTTSMimiInference.decodeFrame(
                latent: latent,
                state: &mimiState,
                model: models.mimiDecoderModel
            )
            sequence = try PocketTTSInferenceUtilities.createSequence(from: latent)
        }

        let measuredFrameCount = Self.warmUpFrameCount - Self.warmUpUnmeasuredFrameCount
        let result = KeyVoxTTSWarmUpResult(
            secondsPerFrame: (CFAbsoluteTimeGetCurrent() - measuredStart) / Double(measuredFrameCount)
        )
        Self.log(
            "Warm-up finished in \(String(format: "%.3f", CFAbsoluteTimeGetCurrent() - warmUpStart))s secondsPerFrame=\(String(format: "%.4f", result.secondsPerFrame)) realtimeFactor=\(String(format: "%.2f", result.realtimeFactor))"
        )
        return result
    }
}
