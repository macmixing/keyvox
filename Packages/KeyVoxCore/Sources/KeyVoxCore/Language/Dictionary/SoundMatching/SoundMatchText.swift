/// The words of a text as sound matching reads them.
struct SoundMatchText: Sendable {
    enum Scope {
        case anyWords
        /// Only a match of all the words.
        case wholeText
    }

    let words: [SoundMatchWord]
    let scope: Scope
}
