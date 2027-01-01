import Foundation

/// Stands for the recording of one transcription, which the runtime holds until its next one starts.
/// What was kept of the transcription is freed with the last copy of this.
public struct ParakeetRecording: Sendable {
    public let id: UUID
    /// The text as the model wrote it, before its spaces were cleaned up.
    public let text: String
    /// How often the model was asked to write it.
    public let stepCount: Int
    /// What the runtime kept, for as long as the recording is in use.
    let contents: (any AnyObject & Sendable)?

    public init(id: UUID = UUID(), text: String, stepCount: Int = 0) {
        self.init(id: id, text: text, stepCount: stepCount, contents: nil)
    }

    init(id: UUID = UUID(), text: String, stepCount: Int, contents: (any AnyObject & Sendable)?) {
        self.id = id
        self.text = text
        self.stepCount = stepCount
        self.contents = contents
    }
}
