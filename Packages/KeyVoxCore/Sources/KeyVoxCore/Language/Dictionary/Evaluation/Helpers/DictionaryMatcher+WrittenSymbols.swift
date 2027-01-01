import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

extension DictionaryMatcher {
    /// Whether the text at the tokens `window` can mean `entry`, going by the symbols and apostrophes it is written with.
    func hasWrittenSymbolEvidence(
        for entry: CompiledEntry,
        window: Range<Int>,
        tokens: [Token],
        text: String
    ) -> Bool {
        guard entry.symbols != nil || entry.isAlternativeForm,
              let range = Range(combinedRange(from: Array(tokens[window])), in: text) else {
            return true
        }
        let words = text[range]

        guard hasApostropheEvidence(for: entry, window: tokens[window], words: words) else { return false }

        guard let symbols = entry.symbols else { return true }
        let before = text[..<range.lowerBound]
        let after = text[range.upperBound...]

        // Right behind a letter or digit, the entry's leading symbol joins two parts of a longer name.
        let writtenLeading = symbols.writtenEdges(before: before, after: after).leading
        if !writtenLeading.isEmpty,
           let previous = before.dropLast(writtenLeading.count).last,
           DictionaryEntrySymbols.isLetterOrNumber(previous) {
            return false
        }

        switch symbols.requirement {
        case .nothing:
            return true
        case .readAloudSymbols:
            return symbols.areReadAloudSymbolsWritten(before: before, words: words, after: after)
        case .symbolsOfOrdinaryWord:
            // Another word that only sounds like the entry is left to scoring, as for an entry without symbols.
            return !isOrdinaryWord(entry.tokens[0])
                || !isSpelledLikeEntry(entry, window: tokens[window], allowingPlural: true)
                || symbols.areEdgesWritten(before: before, after: after)
                || isWrittenLikeEntryName(symbols.words, window: window, tokens: tokens, text: text)
        case .symbolsOfShortWords:
            // The entry's own plural is not a word that sounds like the entry.
            guard isSpelledLikeEntry(entry, window: tokens[window])
                    || !isSpelledLikeEntry(entry, window: tokens[window], allowingPlural: true) else {
                return false
            }
            return symbols.areInnerSymbolsWritten(in: words)
                || isWrittenLikeEntryName(symbols.words, window: window, tokens: tokens, text: text)
                || !(tokens[window].contains { isGrammaticalWord($0) }
                    || tokens[window].allSatisfy {
                        lexicon.isCommonWord($0.normalized) && !DictionaryNumericTokens.isNumberToken($0.normalized)
                    })
        }
    }

    /// Builds the replacement of the tokens `window` by `entry`. Several words that already read that way are proposed
    /// too, so that no other entry replaces a part of them. A single word is not.
    /// Symbols of the entry that are already written next to the words are replaced with them, never repeated.
    func proposedReplacement(
        entry: CompiledEntry,
        suffix: String,
        window: Range<Int>,
        tokens: [Token],
        text: String,
        score: Double,
        requiresPeerSupport: Bool = false
    ) -> ProposedReplacement? {
        var range = combinedRange(from: Array(tokens[window]))

        if let symbols = entry.symbols, let wordsRange = Range(range, in: text) {
            // A plural ending cannot follow a symbol.
            guard suffix != "s" || symbols.trailing.isEmpty else { return nil }

            let words = text[wordsRange]
            let edges = symbols.writtenEdges(
                before: text[..<wordsRange.lowerBound],
                after: text[wordsRange.upperBound...]
            )
            range.location -= edges.leading.utf16.count
            range.length += edges.leading.utf16.count
            if suffix.isEmpty, symbols.canOwnTrailingSymbols(words: words) {
                range.length += edges.trailing.utf16.count
            }
        }

        let ending = suffix == "'s" ? resolvedPossessiveSuffix(basePhrase: entry.phrase, desiredSuffix: suffix) : suffix
        let replacement = entry.phrase + ending
        let written = (text as NSString).substring(with: range)
        guard written != replacement || window.count > 1 else { return nil }

        let difference: ProposedReplacement.Difference
        if written == replacement {
            difference = .none
        } else if written.lowercased() == replacement.lowercased(), !startsInsideWord(range, in: text) {
            difference = .capitals
        } else {
            difference = .words
        }
        return ProposedReplacement(
            tokenStart: window.lowerBound,
            tokenEndExclusive: window.upperBound,
            range: range,
            replacement: replacement,
            score: score,
            requiresPeerSupport: requiresPeerSupport,
            difference: difference
        )
    }

    /// Whether the range begins right after an apostrophe, where the text's tokens end but its word goes on.
    private func startsInsideWord(_ range: NSRange, in text: String) -> Bool {
        guard let lowerBound = Range(range, in: text)?.lowerBound, lowerBound > text.startIndex else { return false }
        return DictionaryTextNormalization.isApostrophe(text[text.index(before: lowerBound)])
    }

    /// The form of the entry that the text would hold needs none. The other form is a guess about how the apostrophe was
    /// written or heard, so the text has to have one, the entry's letters, or the single letters it stands next to.
    private func hasApostropheEvidence(for entry: CompiledEntry, window: ArraySlice<Token>, words: Substring) -> Bool {
        // Long entries are compared word for word anyway.
        guard entry.isAlternativeForm, entry.tokens.count <= Self.maximumScoredTokenCount else { return true }
        guard entry.apostropheForm == .whole || window.count == entry.tokens.count else { return false }

        let letters = window.map(\.normalized).joined().filter { $0 != "'" }
        if words.contains(where: DictionaryTextNormalization.isApostrophe)
            || entry.matchingNormalizedPhrases.contains(where: { $0.filter { $0 != "'" && $0 != " " } == letters }) {
            return true
        }
        let singleLetters = zip(window, entry.tokens).filter { $0.1.count == 1 }
        return entry.apostropheForm == .split && !singleLetters.isEmpty
            && singleLetters.allSatisfy { $0.0.normalized == $0.1 }
    }

    private func isSpelledLikeEntry(
        _ entry: CompiledEntry,
        window: ArraySlice<Token>,
        allowingPlural: Bool = false
    ) -> Bool {
        let observed = window.map(\.normalized).joined()
        var spellings = [observed]
        if observed.hasSuffix("'s") {
            spellings.append(String(observed.dropLast(2)))
        } else if allowingPlural, observed.hasSuffix("s") {
            spellings.append(String(observed.dropLast()))
        }
        return entry.matchingNormalizedPhrases.contains { phrase in
            spellings.contains(phrase.replacingOccurrences(of: " ", with: ""))
        }
    }

    private func isOrdinaryWord(_ word: String) -> Bool {
        word.count == 1 || lexicon.pronunciation(for: word) != nil || lexicon.isCommonWord(word)
    }

    /// Whether the words have the entry's own capitals where a sentence would not put them.
    private func isWrittenLikeEntryName(
        _ entryWords: [String],
        window: Range<Int>,
        tokens: [Token],
        text: String
    ) -> Bool {
        guard window.count == entryWords.count else { return false }

        var hasNameCapital = false
        for (index, entryWord) in zip(window, entryWords) {
            let raw = tokens[index].raw
            guard raw == entryWord || raw == entryWord + "'s" else { return false }
            let startsSentence = index == 0 || hasSentenceBoundaryBetween(tokens[index - 1], tokens[index], in: text)
            if !startsSentence, entryWord.contains(where: \.isUppercase) {
                hasNameCapital = true
            }
        }
        return hasNameCapital
    }

    private func isGrammaticalWord(_ token: Token) -> Bool {
        // Roles of rare short words are often guesses.
        guard token.normalized.count == 1 || lexicon.isCommonWord(token.normalized) else { return false }
        return switch token.lexicalClass {
        case .pronoun, .determiner, .particle, .preposition, .conjunction: true
        default: false
        }
    }
}
