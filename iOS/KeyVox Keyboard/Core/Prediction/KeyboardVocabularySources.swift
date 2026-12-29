import UIKit

/// What the user's personal vocabulary is made from: their KeyVox Dictionary, the system's names and
/// text replacements, and the languages they type in. Equal sources make the same vocabulary, so it is
/// worked out only when they change. The system lists its entries in another order each time it
/// answers, so their order does not count, while two spellings that only look the same do.
struct KeyboardVocabularySources: Equatable {
    /// One of the system's names or text replacements.
    struct LexiconEntry: Hashable {
        let userInput: String
        let documentText: String

        static func == (first: LexiconEntry, second: LexiconEntry) -> Bool {
            isSameSpelling(first.userInput, second.userInput) && isSameSpelling(first.documentText, second.documentText)
        }
    }

    var dictionaryPhrases: [String] = []
    /// The system's entries, as last sent.
    var lexiconEntries: Set<LexiconEntry> = []
    /// The identifiers of the languages the user selected.
    var typingLanguages: [String] = []

    static func == (first: KeyboardVocabularySources, second: KeyboardVocabularySources) -> Bool {
        first.typingLanguages == second.typingLanguages
            && first.lexiconEntries == second.lexiconEntries
            && first.dictionaryPhrases.elementsEqual(second.dictionaryPhrases, by: isSameSpelling)
    }

    /// The entries of `lexicon`, as the system sent it.
    static func entries(of lexicon: UILexicon) -> Set<LexiconEntry> {
        Set(lexicon.entries.map { LexiconEntry(userInput: $0.userInput, documentText: $0.documentText) })
    }

    /// Whether both are written with the same characters: strings compare equal when they look the
    /// same, as an accented letter does to the letter and its accent written apart.
    private static func isSameSpelling(_ first: String, _ second: String) -> Bool {
        first.utf8.elementsEqual(second.utf8)
    }
}
