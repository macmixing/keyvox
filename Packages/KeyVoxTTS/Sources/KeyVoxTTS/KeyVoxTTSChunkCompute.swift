import Foundation

/// What the chunk a frame belongs to has cost to compute so far, and the most a later chunk can
/// ask for before its first audio.
public struct KeyVoxTTSChunkCompute: Sendable, Equatable {
    /// Text prefill steps the chunk ran before its first audio: one for each token, read together.
    public let prefillStepCount: Int
    /// Compute time from the chunk's start until its text prefill finished.
    public let prefillDurationSeconds: Double
    /// Compute time from the chunk's start through this batch, prefill included.
    public let elapsedSeconds: Double
    /// Samples the chunk has generated through this batch.
    public let generatedSampleCount: Int
    /// The most text prefill steps any later chunk runs, one for each token.
    public let largestRemainingPrefillStepCount: Int
    /// The most generation steps that can run between two deliveries of audio, as the samples
    /// those steps make.
    public let maximumGenerationSampleCountBetweenBatches: Int
    /// The most samples the request can still generate after this batch, each unfinished chunk
    /// counted at its generation limit.
    public let maximumRemainingSampleCount: Int

    public init(
        prefillStepCount: Int,
        prefillDurationSeconds: Double,
        elapsedSeconds: Double,
        generatedSampleCount: Int,
        largestRemainingPrefillStepCount: Int,
        maximumGenerationSampleCountBetweenBatches: Int,
        maximumRemainingSampleCount: Int
    ) {
        self.prefillStepCount = prefillStepCount
        self.prefillDurationSeconds = prefillDurationSeconds
        self.elapsedSeconds = elapsedSeconds
        self.generatedSampleCount = generatedSampleCount
        self.largestRemainingPrefillStepCount = largestRemainingPrefillStepCount
        self.maximumGenerationSampleCountBetweenBatches = maximumGenerationSampleCountBetweenBatches
        self.maximumRemainingSampleCount = maximumRemainingSampleCount
    }
}
