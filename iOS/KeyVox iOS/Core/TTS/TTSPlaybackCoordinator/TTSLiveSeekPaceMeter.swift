import Foundation
import KeyVoxTTS

/// Measures a synthesis's current pace from each batch on its own, for a live seek.
///
/// A batch's generation cost is the compute since the previous batch of its chunk over the audio
/// it made, so a slowdown partway through a chunk shows in the next batch instead of being
/// averaged with the chunk's earlier batches. The batch that ends a chunk is not measured: it also
/// carries the step that ends the chunk, which makes no audio.
struct TTSLiveSeekPaceMeter {
    struct Pace: Equatable {
        /// Compute seconds one text prefill step of the current chunk took.
        let prefillSecondsPerStep: Double
        /// Compute seconds a second of audio took over the latest measured batch.
        let generationSecondsPerAudioSecond: Double
    }

    private struct BatchMark {
        let chunkIndex: Int
        let elapsedSeconds: Double
        let generatedSampleCount: Int
    }

    private var lastBatch: BatchMark?

    /// The pace this frame's batch measured, or nil when the frame measures none.
    mutating func record(_ frame: KeyVoxTTSAudioFrame, sampleRate: Double) -> Pace? {
        guard let compute = frame.chunkCompute else { return nil }
        guard frame.isChunkFinalBatch == false else {
            lastBatch = nil
            return nil
        }

        let previous = lastBatch.flatMap { $0.chunkIndex == frame.chunkIndex ? $0 : nil }
        lastBatch = BatchMark(
            chunkIndex: frame.chunkIndex,
            elapsedSeconds: compute.elapsedSeconds,
            generatedSampleCount: compute.generatedSampleCount
        )

        let batchSeconds = compute.elapsedSeconds - (previous?.elapsedSeconds ?? compute.prefillDurationSeconds)
        let batchSampleCount = compute.generatedSampleCount - (previous?.generatedSampleCount ?? 0)
        guard batchSeconds > 0, batchSampleCount > 0 else { return nil }

        return Pace(
            prefillSecondsPerStep: compute.prefillStepCount > 0
                ? compute.prefillDurationSeconds / Double(compute.prefillStepCount)
                : 0,
            generationSecondsPerAudioSecond: batchSeconds / (Double(batchSampleCount) / sampleRate)
        )
    }
}
