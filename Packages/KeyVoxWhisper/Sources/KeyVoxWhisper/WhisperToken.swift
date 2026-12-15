import Foundation

/// One text token of a decoded segment, with the decoder's probability for it and its time in the
/// decoded audio.
public struct WhisperToken: Sendable, Equatable {
    public let text: String
    public let probability: Float
    /// Milliseconds from the start of the decoded audio.
    public let startTime: Int
    public let endTime: Int

    public init(text: String, probability: Float, startTime: Int, endTime: Int) {
        self.text = text
        self.probability = probability
        self.startTime = startTime
        self.endTime = endTime
    }
}
