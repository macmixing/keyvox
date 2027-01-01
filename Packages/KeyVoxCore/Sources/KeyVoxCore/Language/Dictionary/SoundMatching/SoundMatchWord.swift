import KeyVoxPronunciation

/// What sound matching knows about one word of the text.
struct SoundMatchWord {
    enum Standing {
        case everyday
        /// The lexicon has its phonemes.
        case known
        /// The lexicon lists it without phonemes.
        case listed
        case unknown
    }

    enum Link {
        /// Punctuation or a line break keeps it apart from the word before it.
        case apart
        case joined
        /// An "&" stands between it and the word before it.
        case joinedByAmpersand
    }

    let normalized: String
    let standing: Standing
    let phonemes: [Phoneme]
    let link: Link
    /// Written with a capital that tells a name from an ordinary word.
    let isWrittenAsName: Bool
    /// A number in letters.
    let isNumber: Bool
    /// Digits, contractions and abbreviations never become part of an entry.
    let takesPart: Bool
}
