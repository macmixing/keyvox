import Foundation

/// How much audio playback has to hold so that a synthesis running at its measured compute costs
/// delivers every later batch before playback reaches it.
enum TTSComputeRunwayPolicy {
    /// The longest wait for audio still ahead, plus what playback outruns the synthesis by.
    ///
    /// The longest wait is a later chunk's first audio: its text prefill, at most the largest
    /// remaining prefill at the measured cost per step, then the most generation that can run
    /// between two batches at the measured generation cost. A synthesis whose chunks come slower
    /// than they play also falls behind by the extra compute time of the most audio still ahead,
    /// each unfinished chunk counted at its generation limit.
    static func requiredBufferedSampleCount(
        costs: TTSSynthesisComputeCosts,
        sampleRate: Double,
        largestRemainingPrefillStepCount: Int,
        maximumGenerationSampleCountBetweenBatches: Int,
        maximumRemainingSampleCount: Int
    ) -> Int {
        let longestPrefillSamples = costs.prefillSecondsPerStep * Double(largestRemainingPrefillStepCount) * sampleRate
        let longestGenerationSamples = costs.generationSecondsPerAudioSecond
            * Double(maximumGenerationSampleCountBetweenBatches)
        let shortfallSamples = Double(maximumRemainingSampleCount) * max(0, (1.0 / costs.chunkSpeed) - 1.0)
        return Int((longestPrefillSamples + longestGenerationSamples + shortfallSamples).rounded(.up))
    }
}
