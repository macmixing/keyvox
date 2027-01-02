/// The recording a text was recognized from, while the speech engine still holds it.
protocol RecordedSpeech: Sendable {
    var engine: RecordingCheckPolicy.Engine { get }
    /// The text as the engine wrote it. Only its spaces and capitals may differ from the text in use.
    var text: String { get }
    /// How many steps the engine took to write it.
    var stepCount: Int { get }
    /// How well other wordings fit the recording. Nil for a wording that cannot be compared, or that
    /// would take more than `maximumStepCount` steps together with the more promising ones.
    func fits(of wordings: [RecordedWording], maximumStepCount: Int) async -> [RecordedWordingFit?]
}

/// Another wording for a part of the text.
struct RecordedWording: Sendable {
    /// In UTF-8 offsets of the recording's text.
    let range: Range<Int>
    let text: String
    /// How far above its least difference the wording must seem for the engine to run again for it.
    let minimumLead: Float
    /// What speaks for the wording besides the recording, in log probability. The one with the most
    /// support counts among several for the same words, and the engine answers for it first.
    let advantage: @Sendable (_ tokenCount: Int) -> Float
    /// The least difference that is of any use, by the number of tokens the wording takes.
    let minimumDifference: @Sendable (_ tokenCount: Int) -> Float
}

struct RecordedWordingFit: Sendable {
    /// The log probability of the wording less that of the words heard in its place, or nil when it
    /// is below the least difference asked for.
    let difference: Float?
    /// The log probability of the words heard, averaged over their tokens.
    let heardLogProbability: Float
    let tokenCount: Int
}
