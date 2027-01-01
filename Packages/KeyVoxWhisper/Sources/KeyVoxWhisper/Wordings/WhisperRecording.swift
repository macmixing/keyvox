import Foundation

/// Stands for the recording of one transcription, which the model holds until its next one starts.
public struct WhisperRecording: Sendable {
    let id: UUID
    /// The texts of all segments as the model wrote them, one behind the other.
    public let text: String
}
