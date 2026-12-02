import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    /// Starts playback of a synthesis that keeps the GPU in the background once the buffer covers
    /// the runway its own measured compute asks for.
    ///
    /// Playback starts at any batch on the costs of every batch so far, or as a chunk finishes on
    /// the costs of whole chunks. Frames that report no compute leave nothing to measure, and
    /// playback then waits for the whole stream.
    func startOnComputeRunwayIfReady(for frame: KeyVoxTTSAudioFrame) {
        let liveRunway = recordComputeRunway(for: frame)
        let settledRunway = computeRunwaySampleCount(costs: synthesisComputeMeter.settledCosts, frame: frame)
        let coversSettledRunway = frame.isChunkFinalBatch
            && settledRunway.map { queuedSampleCount >= $0 } == true
        let coversLiveRunway = liveRunway.map { queuedSampleCount >= $0 } == true
        let isStreamComplete = frame.isChunkFinalBatch && frame.chunkIndex == frame.chunkCount - 1

        if let runway = liveRunway {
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

    /// Measures the frame's compute and keeps the runway its live costs ask for, so a live seek
    /// knows how much audio has to stay ahead of the playhead.
    @discardableResult
    func recordComputeRunway(for frame: KeyVoxTTSAudioFrame) -> Int? {
        synthesisComputeMeter.record(frame, sampleRate: playbackFormat.sampleRate)
        let liveRunway = computeRunwaySampleCount(costs: synthesisComputeMeter.liveCosts, frame: frame)
        if let liveRunway {
            latestComputeRunwaySampleCount = liveRunway
        }
        return liveRunway
    }

    private func computeRunwaySampleCount(costs: TTSSynthesisComputeCosts?, frame: KeyVoxTTSAudioFrame) -> Int? {
        guard let costs, let compute = frame.chunkCompute else { return nil }
        return TTSComputeRunwayPolicy.requiredBufferedSampleCount(
            costs: costs,
            sampleRate: playbackFormat.sampleRate,
            largestRemainingPrefillStepCount: compute.largestRemainingPrefillStepCount,
            maximumGenerationSampleCountBetweenBatches: compute.maximumGenerationSampleCountBetweenBatches,
            maximumRemainingSampleCount: compute.maximumRemainingSampleCount
        )
    }
}
