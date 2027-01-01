/// Another wording for a part of a transcription.
public struct ParakeetWording: Sendable {
    /// The part it stands in for, in UTF-8 offsets of the recording's text.
    public let range: Range<Int>
    public let text: String
    /// The least difference that is of any use, by the number of tokens the wording takes.
    /// Scoring stops as soon as the wording falls below it.
    public let minimumDifference: @Sendable (_ tokenCount: Int) -> Float
    /// How far above its least difference the wording still has to be after what the model answered
    /// during the transcription, for the model to run again for it.
    public let minimumLead: Float

    public init(
        range: Range<Int>,
        text: String,
        minimumLead: Float = 0,
        minimumDifference: @escaping @Sendable (_ tokenCount: Int) -> Float
    ) {
        self.range = range
        self.text = text
        self.minimumLead = minimumLead
        self.minimumDifference = minimumDifference
    }
}

/// How well a wording fits the recording.
public struct ParakeetWordingFit: Sendable, Equatable {
    /// The log probability of the wording less that of the words heard in its place, or nil when it
    /// is below the least difference asked for.
    public let difference: Float?
    /// The number of tokens the wording takes.
    public let tokenCount: Int

    public init(difference: Float?, tokenCount: Int) {
        self.difference = difference
        self.tokenCount = tokenCount
    }
}
