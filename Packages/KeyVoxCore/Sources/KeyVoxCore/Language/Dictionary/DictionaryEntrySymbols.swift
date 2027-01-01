import Foundation
import KeyVoxPronunciation

/// The symbols an entry is written with, which its normalized tokens leave out.
struct DictionaryEntrySymbols {
    /// Symbols that are read aloud, so an entry that has one was only said when the text has it too.
    private static let readAloud: Set<Character> = ["+", "#", "@", "%", "="]
    /// Marks nobody says or transcribes, so the word alone still means the entry.
    private static let unspokenMarks: Set<Character> = ["®", "©", "™", "℠"]
    private static let sentencePunctuation: Set<Character> = [".", ",", ";", ":", "!", "?", "…"]

    /// What has to be written in the text before the entry may replace it.
    enum Requirement {
        case nothing
        /// Every symbol that is read aloud.
        case readAloudSymbols
        /// The symbols, when the words alone are an ordinary word.
        case symbolsOfOrdinaryWord
        /// The symbols, when the words alone are ordinary short words.
        case symbolsOfShortWords
    }

    /// Everything before the first and after the last letter or digit of the phrase.
    let leading: String
    let trailing: String
    /// The symbols in between, without spaces and apostrophes.
    let inner: String
    /// The words as the phrase writes them.
    let words: [String]
    let requirement: Requirement

    init?(phrase: String, tokens: [String]) {
        let characters = Array(phrase)
        guard let first = characters.firstIndex(where: Self.isLetterOrNumber),
              let last = characters.lastIndex(where: Self.isLetterOrNumber) else {
            return nil
        }

        leading = String(characters[..<first])
        trailing = String(characters[(last + 1)...])
        inner = Self.symbols(in: characters[first...last])
        guard !leading.isEmpty || !trailing.isEmpty || !inner.isEmpty else { return nil }

        words = characters[first...last]
            .split { !Self.isLetterOrNumber($0) && !DictionaryTextNormalization.isApostrophe($0) }
            .map { String($0) }

        let hasDistinguishingEdge = (leading + trailing).contains {
            !DictionaryTextNormalization.isApostrophe($0) && !$0.isWhitespace && !Self.unspokenMarks.contains($0)
        }
        if (leading + inner + trailing).contains(where: Self.readAloud.contains) {
            requirement = .readAloudSymbols
        } else if tokens.count == 1, hasDistinguishingEdge {
            requirement = .symbolsOfOrdinaryWord
        } else if tokens.count > 1, !inner.isEmpty,
                  tokens.allSatisfy({ $0.count < StandardEvaluationPolicy.minimumSingleTokenLength }) {
            requirement = .symbolsOfShortWords
        } else {
            requirement = .nothing
        }
    }

    var hasSentencePunctuationInside: Bool {
        inner.contains(where: Self.sentencePunctuation.contains)
    }

    /// The text before and after the words, as far as it is the entry's own leading and trailing symbols.
    func writtenEdges(
        before: Substring,
        after: Substring
    ) -> (leading: Substring, trailing: Substring) {
        let writtenLeading = before.suffix(leading.count)
        let writtenTrailing = after.prefix(trailing.count)
        return (
            leading: Self.areSame(writtenLeading, leading) ? writtenLeading : before.suffix(0),
            trailing: Self.areSame(writtenTrailing, trailing) ? writtenTrailing : after.prefix(0)
        )
    }

    /// Whether `words` holds the entry's inner symbols, in order.
    func areInnerSymbolsWritten(in words: Substring) -> Bool {
        Self.isSubsequence(inner, of: words)
    }

    /// Whether a closing bracket or quote after the words can belong to the entry. One that opened before the words,
    /// or outside them, is not the entry's own.
    func canOwnTrailingSymbols(words: Substring) -> Bool {
        trailing.allSatisfy { Self.sentencePunctuation.contains($0) || Self.readAloud.contains($0) }
            || areInnerSymbolsWritten(in: words)
    }

    func areReadAloudSymbolsWritten(before: Substring, words: Substring, after: Substring) -> Bool {
        let edges = writtenEdges(before: before, after: after)
        return (!leading.contains(where: Self.readAloud.contains) || !edges.leading.isEmpty)
            && (!trailing.contains(where: Self.readAloud.contains) || !edges.trailing.isEmpty)
            && Self.isSubsequence(inner.filter(Self.readAloud.contains), of: words)
    }

    func areEdgesWritten(before: Substring, after: Substring) -> Bool {
        let edges = writtenEdges(before: before, after: after)
        return edges.leading.count == leading.count && edges.trailing.count == trailing.count
    }

    static func isLetterOrNumber(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    private static func symbols(in characters: some Sequence<Character>) -> String {
        String(characters.filter {
            !isLetterOrNumber($0) && !$0.isWhitespace && !DictionaryTextNormalization.isApostrophe($0)
        })
    }

    private static func areSame(_ written: Substring, _ symbols: String) -> Bool {
        written.count == symbols.count && zip(written, symbols).allSatisfy { lhs, rhs in
            lhs == rhs
                || (DictionaryTextNormalization.isApostrophe(lhs) && DictionaryTextNormalization.isApostrophe(rhs))
        }
    }

    private static func isSubsequence(_ symbols: some StringProtocol, of text: Substring) -> Bool {
        var remaining = text[...]
        for symbol in symbols {
            guard let index = remaining.firstIndex(of: symbol) else { return false }
            remaining = remaining[remaining.index(after: index)...]
        }
        return true
    }
}
