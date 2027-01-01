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

    /// Everything before the first and after the last letter or digit of the phrase. Raised digits and fractions count as
    /// symbols there, since the text's words end before them.
    let leading: String
    let trailing: String
    /// The symbols in between in their plain forms, without spaces and apostrophes.
    let inner: String
    /// The words as the phrase writes them.
    let words: [String]
    let requirement: Requirement

    init?(phrase: String, tokens: [String]) {
        let characters = Array(phrase)
        guard let first = characters.firstIndex(where: Self.canEndWord),
              let last = characters.lastIndex(where: Self.canEndWord) else {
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
        let writtenTrailing = after.prefix(Self.lengthOfSymbols(trailing, startingIn: after))
        return (
            leading: before.suffix(Self.lengthOfSymbols(leading.reversed(), startingIn: before.reversed())),
            trailing: writtenTrailing.isEmpty ? trailingAfterSpace(in: after) : writtenTrailing
        )
    }

    /// The entry's closing punctuation with the space before it, when the text has one there. Right before a letter or
    /// digit it opens the next word instead.
    private func trailingAfterSpace(in after: Substring) -> Substring {
        let spaces = after.prefix { $0.isWhitespace && !$0.isNewline }
        guard !spaces.isEmpty, trailing.allSatisfy(Self.sentencePunctuation.contains) else { return after.prefix(0) }
        let length = Self.lengthOfSymbols(trailing, startingIn: after.dropFirst(spaces.count))
        guard length > 0,
              after.dropFirst(spaces.count + length).first.map(Self.isLetterOrNumber) != true else {
            return after.prefix(0)
        }
        return after.prefix(spaces.count + length)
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
        return edges.leading.isEmpty == leading.isEmpty && edges.trailing.isEmpty == trailing.isEmpty
    }

    static func isLetterOrNumber(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    /// Whether a word of the text can begin or end with `character`.
    private static func canEndWord(_ character: Character) -> Bool {
        isLetterOrNumber(character) && character.unicodeScalars.first?.properties.generalCategory != .otherNumber
    }

    private static func symbols(in characters: some Sequence<Character>) -> String {
        characters.reduce(into: "") { symbols, character in
            if !isLetterOrNumber(character), !character.isWhitespace, !DictionaryTextNormalization.isApostrophe(character) {
                symbols += plainForm(of: character)
            }
        }
    }

    /// The one form that stands for all the ways the same mark is written, like the curly and the straight quote.
    private static func plainForm(of character: Character) -> String {
        guard !character.isASCII, !unspokenMarks.contains(character), !isLetterOrNumber(character) else {
            return String(character)
        }
        return String(String(character).precomposedStringWithCompatibilityMapping.map { mark in
            switch mark {
            case "‘", "’", "‚", "‛", "ʼ", "ʻ": "'"
            case "“", "”", "„", "‟", "«", "»": "\""
            default: mark.unicodeScalars.first?.properties.generalCategory == .dashPunctuation ? "-" : mark
            }
        })
    }

    /// The number of characters at the start of `text` that are `symbols` in any of their forms, or 0. One mark can be
    /// as long as several, like an ellipsis and its three periods.
    private static func lengthOfSymbols(
        _ symbols: some Sequence<Character>,
        startingIn text: some Sequence<Character>
    ) -> Int {
        var remaining = symbols.reduce(into: "") { $0 += plainForm(of: $1) }[...]
        guard !remaining.isEmpty else { return 0 }

        var length = 0
        for character in text {
            let plain = plainForm(of: character)
            guard remaining.hasPrefix(plain) else { return 0 }
            remaining = remaining.dropFirst(plain.count)
            length += 1
            if remaining.isEmpty { return length }
        }
        return 0
    }

    private static func isSubsequence(_ symbols: some StringProtocol, of text: Substring) -> Bool {
        var remaining = text.reduce(into: "") { $0 += plainForm(of: $1) }[...]
        for symbol in symbols {
            guard let index = remaining.firstIndex(of: symbol) else { return false }
            remaining = remaining[remaining.index(after: index)...]
        }
        return true
    }
}
