import Foundation
import KeyVoxTTS

/// What a synthesis request's compute has cost, at its worst, over the frames measured.
struct TTSSynthesisComputeCosts: Equatable {
    /// Compute seconds one text prefill step took.
    let prefillSecondsPerStep: Double
    /// Compute seconds a second of audio took to generate once prefill was done.
    let generationSecondsPerAudioSecond: Double
    /// Seconds of audio a chunk made per compute second, prefill included.
    let chunkSpeed: Double

    init(prefillSecondsPerStep: Double, generationSecondsPerAudioSecond: Double, chunkSpeed: Double) {
        self.prefillSecondsPerStep = prefillSecondsPerStep
        self.generationSecondsPerAudioSecond = generationSecondsPerAudioSecond
        self.chunkSpeed = chunkSpeed
    }

    /// The costs of one chunk through the batch that reported them, once it has made audio.
    init?(_ compute: KeyVoxTTSChunkCompute, sampleRate: Double) {
        guard compute.generatedSampleCount > 0, compute.elapsedSeconds > 0 else { return nil }
        let audioSeconds = Double(compute.generatedSampleCount) / sampleRate
        prefillSecondsPerStep = compute.prefillStepCount > 0
            ? compute.prefillDurationSeconds / Double(compute.prefillStepCount)
            : 0
        generationSecondsPerAudioSecond = max(0, compute.elapsedSeconds - compute.prefillDurationSeconds) / audioSeconds
        chunkSpeed = audioSeconds / compute.elapsedSeconds
    }

    /// The costlier of each measure.
    func worst(with other: TTSSynthesisComputeCosts) -> TTSSynthesisComputeCosts {
        TTSSynthesisComputeCosts(
            prefillSecondsPerStep: max(prefillSecondsPerStep, other.prefillSecondsPerStep),
            generationSecondsPerAudioSecond: max(generationSecondsPerAudioSecond, other.generationSecondsPerAudioSecond),
            chunkSpeed: min(chunkSpeed, other.chunkSpeed)
        )
    }
}
