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
        guard entry.symbols != nil || entry.splitsAtApostrophes,
              let range = Range(combinedRange(from: Array(tokens[window])), in: text) else {
            return true
        }
        let words = text[range]

        if entry.splitsAtApostrophes {
            guard window.count == entry.tokens.count,
                  words.contains(where: DictionaryTextNormalization.isApostrophe)
                    || isSpelledLikeEntry(entry, window: tokens[window]) else {
                return false
            }
        }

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
            return !isOrdinaryWord(window: tokens[window])
                || symbols.areEdgesWritten(before: before, after: after)
                || isWrittenLikeEntryName(symbols.words, window: window, tokens: tokens, text: text)
        case .symbolsOfShortWords:
            // Words this short sound like too many others, so only the entry's own words count.
            guard isSpelledLikeEntry(entry, window: tokens[window]) else { return false }
            return symbols.areInnerSymbolsWritten(in: words)
                || isWrittenLikeEntryName(symbols.words, window: window, tokens: tokens, text: text)
                || !tokens[window].contains { isGrammaticalWord($0) }
        }
    }

    /// Builds the replacement of the tokens `window` by `entry`, or nil when the text already reads that way.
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
        guard (text as NSString).substring(with: range) != replacement else { return nil }

        return ProposedReplacement(
            tokenStart: window.lowerBound,
            tokenEndExclusive: window.upperBound,
            range: range,
            replacement: replacement,
            score: score,
            requiresPeerSupport: requiresPeerSupport
        )
    }

    private func isSpelledLikeEntry(_ entry: CompiledEntry, window: ArraySlice<Token>) -> Bool {
        let observed = window.map(\.normalized).joined()
        let stem = observed.hasSuffix("'s") ? String(observed.dropLast(2)) : observed
        return entry.matchingNormalizedPhrases.contains { phrase in
            let spelling = phrase.replacingOccurrences(of: " ", with: "")
            return spelling == observed || spelling == stem
        }
    }

    private func isOrdinaryWord(window: ArraySlice<Token>) -> Bool {
        guard window.count == 1, let word = window.first?.normalized else { return false }
        return word.count == 1 || lexicon.pronunciation(for: word) != nil || lexicon.isCommonWord(word)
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
        switch token.lexicalClass {
        case .pronoun, .determiner, .particle, .preposition, .conjunction: true
        default: false
        }
    }
}
