/// The words of a text as sound matching reads them.
struct SoundMatchText: Sendable {
    enum Scope {
        case anyWords
        /// Only a match that leaves no word behind that the lexicon lacks.
        case knownText
    }

    let words: [SoundMatchWord]
    let scope: Scope
}
