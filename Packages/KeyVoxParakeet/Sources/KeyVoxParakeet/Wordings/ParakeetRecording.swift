import Foundation

/// Stands for the recording of one transcription, which the runtime holds until its next one starts.
public struct ParakeetRecording: Sendable, Equatable {
    public let id: UUID
    /// The text as the model wrote it, before its spaces were cleaned up.
    public let text: String

    public init(id: UUID = UUID(), text: String) {
        self.id = id
        self.text = text
    }
}
