/// The recording a text was recognized from, while the speech engine still holds it.
protocol RecordedSpeech: Sendable {
    var engine: RecordingCheckPolicy.Engine { get }
    /// The text as the engine wrote it. Only its spaces and capitals may differ from the text in use.
    var text: String { get }
    /// How well other wordings fit the recording. Nil for a wording that cannot be compared.
    func fits(of wordings: [RecordedWording]) async -> [RecordedWordingFit?]
}

/// Another wording for a part of the text.
struct RecordedWording: Sendable {
    /// In UTF-8 offsets of the recording's text.
    let range: Range<Int>
    let text: String
    /// The least difference that is of any use, by the number of tokens the wording takes.
    let minimumDifference: @Sendable (_ tokenCount: Int) -> Float
}

struct RecordedWordingFit: Sendable {
    /// The log probability of the wording less that of the words heard in its place, or nil when it
    /// is below the least difference asked for.
    let difference: Float?
    let tokenCount: Int
}
