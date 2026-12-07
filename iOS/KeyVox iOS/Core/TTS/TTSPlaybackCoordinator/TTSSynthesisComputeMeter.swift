import Foundation
import KeyVoxTTS

/// Measures a synthesis request's compute costs from the frames it delivers.
struct TTSSynthesisComputeMeter {
    /// The worst costs over whole chunks only; none until a chunk has finished.
    private(set) var settledCosts: TTSSynthesisComputeCosts?
    /// The worst costs over every batch delivered, the chunk in progress included. Its chunk
    /// speed is the slowest whole chunk's, or the first chunk's so far until one has finished.
    private(set) var liveCosts: TTSSynthesisComputeCosts?

    mutating func record(_ frame: KeyVoxTTSAudioFrame, sampleRate: Double) {
        guard let compute = frame.chunkCompute,
              let batchCosts = TTSSynthesisComputeCosts(compute, sampleRate: sampleRate) else {
            return
        }

        if frame.isChunkFinalBatch {
            settledCosts = settledCosts?.worst(with: batchCosts) ?? batchCosts
        }
        liveCosts = TTSSynthesisComputeCosts(
            prefillSecondsPerStep: max(liveCosts?.prefillSecondsPerStep ?? 0, batchCosts.prefillSecondsPerStep),
            generationSecondsPerAudioSecond: max(
                liveCosts?.generationSecondsPerAudioSecond ?? 0,
                batchCosts.generationSecondsPerAudioSecond
            ),
            chunkSpeed: settledCosts?.chunkSpeed ?? batchCosts.chunkSpeed
        )
    }
}
