import AVFoundation
import Foundation
import KeyVoxTTS

extension TTSPlaybackCoordinator {
    /// Keeps the longest wait for audio still ahead at the pace this frame's batch measured, so a
    /// live seek holds more than the start lead only while the synthesis runs slower than it did.
    /// A frame that measures no pace keeps the wait the latest measured batch asked for.
    func recordLiveSeekCurrentLongestWait(for frame: KeyVoxTTSAudioFrame) {
        guard let compute = frame.chunkCompute,
              let pace = liveSeekPaceMeter.record(frame, sampleRate: playbackFormat.sampleRate) else {
            return
        }
        liveSeekCurrentLongestWaitSampleCount = TTSComputeRunwayPolicy.longestWaitSampleCount(
            prefillSecondsPerStep: pace.prefillSecondsPerStep,
            generationSecondsPerAudioSecond: pace.generationSecondsPerAudioSecond,
            sampleRate: playbackFormat.sampleRate,
            largestRemainingPrefillStepCount: compute.largestRemainingPrefillStepCount,
            maximumGenerationSampleCountBetweenBatches: compute.maximumGenerationSampleCountBetweenBatches
        )
    }
}
