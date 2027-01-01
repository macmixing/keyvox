import Foundation

/// Stands for the recording of one transcription, which the model holds until its next one starts.
/// What was kept of the transcription is freed with the last copy of this.
public struct WhisperRecording: Sendable {
    /// The texts of all segments as the model wrote them, one behind the other.
    public let text: String
    /// How many steps the decoder took to write them.
    public let stepCount: Int
    let held: WhisperHeldRecording
}
