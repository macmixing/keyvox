import KeyVoxPronunciation

/// What sound matching knows about one word of the text.
struct SoundMatchWord {
    enum Standing {
        case everyday
        /// The lexicon has its phonemes, or those of the verb it is a form of, or engines write it right.
        case known
        /// A rare word the lexicon lists without phonemes, or one that joins two words it knows.
        case listed
        case unknown
    }

    enum Link {
        /// Punctuation or a line break keeps it apart from the word before it.
        case apart
        case joined
        /// A hyphen without spaces stands between it and the word before it.
        case hyphenated
        /// An "&" stands between it and the word before it.
        case joinedByAmpersand
    }

    let normalized: String
    let standing: Standing
    let phonemes: [Phoneme]
    let link: Link
    /// Written with a capital that tells a name from an ordinary word.
    let isWrittenAsName: Bool
    /// Written with the capital of a name that speech engines know.
    let isFamiliarName: Bool
    /// Written with the capital of a name that speech engines know or many people have.
    let isOwnName: Bool
    /// Written like an ordinary word, which speech engines rarely do with a name they do not know.
    let isLowercase: Bool
    /// Written together with the word before it as one name.
    let continuesName: Bool
    /// The region of the town before it, with a comma between them.
    let specifiesName: Bool
    /// A word that names nothing, such as an article that holds a sentence together or a greeting.
    let isFunctionWord: Bool
    /// Written in capitals that stand for spelled letters.
    let isSpelled: Bool
    /// A number in letters.
    let isNumber: Bool
    /// Digits, contractions, abbreviations, and the words of an address or a path never become part
    /// of an entry.
    let takesPart: Bool

    /// Whether the lexicon says how it sounds, so a word that only sounds close to it was not meant.
    var isKnown: Bool { standing == .everyday || standing == .known }

    /// Whether the lexicon has it at all. A rare word written as a name may be one nobody knows, spelled like it.
    var isListed: Bool { isKnown || standing == .listed && !isWrittenAsName }

    /// Whether it says something by itself: a known word, or an abbreviation, whose letters were all heard.
    var isMeant: Bool { isKnown || isSpelled }
}
