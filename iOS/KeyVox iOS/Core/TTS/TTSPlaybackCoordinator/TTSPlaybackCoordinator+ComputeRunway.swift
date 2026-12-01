import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    /// Starts playback of a synthesis that keeps the GPU in the background once the buffer covers
    /// the runway its own measured compute asks for.
    ///
    /// Normal Mode starts as a chunk finishes, on the costs of whole chunks. Fast Mode starts on
    /// that same rule or, at any batch, on the costs of every batch so far, so it never starts
    /// later. Frames that report no compute leave nothing to measure, and playback then waits for
    /// the whole stream.
    func startOnComputeRunwayIfReady(for frame: KeyVoxTTSAudioFrame) {
        synthesisComputeMeter.record(frame, sampleRate: playbackFormat.sampleRate)
        let settledRunway = computeRunwaySampleCount(costs: synthesisComputeMeter.settledCosts, frame: frame)
        let liveRunway = computeRunwaySampleCount(costs: synthesisComputeMeter.liveCosts, frame: frame)
        let coversSettledRunway = frame.isChunkFinalBatch
            && settledRunway.map { queuedSampleCount >= $0 } == true
        let coversLiveRunway = fastModeEnabled
            && liveRunway.map { queuedSampleCount >= $0 } == true
        let isStreamComplete = frame.isChunkFinalBatch && frame.chunkIndex == frame.chunkCount - 1

        if let runway = fastModeEnabled ? liveRunway : settledRunway ?? liveRunway {
            activeRequiredStartSampleCount = max(1, runway)
            activeSilentStartSampleCount = activeRequiredStartSampleCount
            onPreparationProgress?(
                min(queuedSampleCount, activeSilentStartSampleCount),
                activeSilentStartSampleCount,
                false
            )
        }
        Self.log(
            "Prebuffering on compute runway chunk=\(frame.chunkIndex + 1)/\(frame.chunkCount) chunkID=\(frame.chunkDebugID) frameIndex=\(frame.frameIndex) queuedSamples=\(queuedSampleCount) settledRunwaySamples=\(settledRunway.map(String.init) ?? "-") liveRunwaySamples=\(liveRunway.map(String.init) ?? "-") remainingEstimatedSamples=\(frame.estimatedRemainingSampleCount)"
        )

        guard coversSettledRunway || coversLiveRunway || isStreamComplete else { return }
        if activeSilentStartSampleCount == 0 {
            // Nothing was measured, so the whole stream is what playback waited for.
            activeSilentStartSampleCount = max(1, queuedSampleCount)
        }
        flushPendingStartBuffers()
    }

    private func computeRunwaySampleCount(costs: TTSSynthesisComputeCosts?, frame: KeyVoxTTSAudioFrame) -> Int? {
        guard let costs, let compute = frame.chunkCompute else { return nil }
        return TTSComputeRunwayPolicy.requiredBufferedSampleCount(
            costs: costs,
            sampleRate: playbackFormat.sampleRate,
            largestRemainingPrefillStepCount: compute.largestRemainingPrefillStepCount,
            maximumGenerationSampleCountBetweenBatches: compute.maximumGenerationSampleCountBetweenBatches,
            remainingEstimatedSampleCount: frame.estimatedRemainingSampleCount
        )
    }
}
