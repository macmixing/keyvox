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
        let longestWaitSamples = longestWaitSamples(
            prefillSecondsPerStep: costs.prefillSecondsPerStep,
            generationSecondsPerAudioSecond: costs.generationSecondsPerAudioSecond,
            sampleRate: sampleRate,
            largestRemainingPrefillStepCount: largestRemainingPrefillStepCount,
            maximumGenerationSampleCountBetweenBatches: maximumGenerationSampleCountBetweenBatches
        )
        let shortfallSamples = Double(maximumRemainingSampleCount) * max(0, (1.0 / costs.chunkSpeed) - 1.0)
        return Int((longestWaitSamples + shortfallSamples).rounded(.up))
    }

    /// The longest wait for audio still ahead alone: a later chunk's text prefill at the given
    /// cost per step, then the most generation between two batches at the given generation cost.
    static func longestWaitSampleCount(
        prefillSecondsPerStep: Double,
        generationSecondsPerAudioSecond: Double,
        sampleRate: Double,
        largestRemainingPrefillStepCount: Int,
        maximumGenerationSampleCountBetweenBatches: Int
    ) -> Int {
        Int(longestWaitSamples(
            prefillSecondsPerStep: prefillSecondsPerStep,
            generationSecondsPerAudioSecond: generationSecondsPerAudioSecond,
            sampleRate: sampleRate,
            largestRemainingPrefillStepCount: largestRemainingPrefillStepCount,
            maximumGenerationSampleCountBetweenBatches: maximumGenerationSampleCountBetweenBatches
        ).rounded(.up))
    }

    private static func longestWaitSamples(
        prefillSecondsPerStep: Double,
        generationSecondsPerAudioSecond: Double,
        sampleRate: Double,
        largestRemainingPrefillStepCount: Int,
        maximumGenerationSampleCountBetweenBatches: Int
    ) -> Double {
        let longestPrefillSamples = prefillSecondsPerStep * Double(largestRemainingPrefillStepCount) * sampleRate
        let longestGenerationSamples = generationSecondsPerAudioSecond
            * Double(maximumGenerationSampleCountBetweenBatches)
        return longestPrefillSamples + longestGenerationSamples
    }
}
