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
                || isSpelledOneByOne(entry, window: window, tokens: tokens, text: text)
                || isWrittenLikeEntryName(symbols.words, window: window, tokens: tokens, text: text)
        case .symbolsOfShortWords:
            // The entry's own plural is not a word that sounds like the entry.
            guard isSpelledLikeEntry(entry, window: tokens[window])
                    || !isSpelledLikeEntry(entry, window: tokens[window], allowingPlural: true) else {
                return false
            }
            return symbols.areInnerSymbolsWritten(in: words)
                || isSpelledOneByOne(entry, window: window, tokens: tokens, text: text)
                || isWrittenLikeEntryName(symbols.words, window: window, tokens: tokens, text: text)
                || !(tokens[window].contains { isGrammaticalWord($0) }
                    || tokens[window].allSatisfy {
                        lexicon.isCommonWord($0.normalized) && !DictionaryNumericTokens.isNumberToken($0.normalized)
                    })
        }
    }

    /// Builds the replacement of the tokens `window` by `entry` and the ending said after it.
    func proposedReplacement(
        entry: CompiledEntry,
        suffix: String,
        window: Range<Int>,
        tokens: [Token],
        text: String,
        score: Double,
        requiresPeerSupport: Bool = false
    ) -> ProposedReplacement? {
        // A plural ending cannot follow a symbol.
        guard suffix != "s" || entry.symbols?.trailing.isEmpty ?? true else { return nil }
        let ending = suffix == "'s" ? resolvedPossessiveSuffix(basePhrase: entry.phrase, desiredSuffix: suffix) : suffix
        return proposedReplacement(
            entry: entry,
            inflected: entry.phrase + ending,
            window: window,
            tokens: tokens,
            text: text,
            score: score,
            requiresPeerSupport: requiresPeerSupport
        )
    }

    /// Builds the replacement of the tokens `window` by `replacement`, which is `entry` with its ending. Several words
    /// that already read that way are proposed too, so that no other entry replaces a part of them. A single word is not.
    /// Symbols of the entry that are already written next to the words are replaced with them, never repeated.
    func proposedReplacement(
        entry: CompiledEntry,
        inflected replacement: String,
        window: Range<Int>,
        tokens: [Token],
        text: String,
        score: Double,
        requiresPeerSupport: Bool = false
    ) -> ProposedReplacement? {
        var range = combinedRange(from: Array(tokens[window]))

        if let symbols = entry.symbols, let wordsRange = Range(range, in: text) {
            let words = text[wordsRange]
            let edges = symbols.writtenEdges(
                before: text[..<wordsRange.lowerBound],
                after: text[wordsRange.upperBound...]
            )
            range.location -= edges.leading.utf16.count
            range.length += edges.leading.utf16.count
            if replacement == entry.phrase, symbols.canOwnTrailingSymbols(words: words) {
                range.length += edges.trailing.utf16.count
            }
        }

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

    /// Whether the words are single letters and digits that spell exactly the entry, and are not part of a longer spelling.
    private func isSpelledOneByOne(
        _ entry: CompiledEntry,
        window: Range<Int>,
        tokens: [Token],
        text: String
    ) -> Bool {
        guard window.count > 1,
              window.allSatisfy({ isSpokenCharacter(tokens[$0]) }),
              window.dropFirst().allSatisfy({
                  textBetweenTokens(before: $0, tokens: tokens, text: text).allSatisfy(\.isWhitespace)
              }),
              isSpelledLikeEntry(entry, window: tokens[window]),
              !startsWithArticle(window, tokens: tokens) else {
            return false
        }

        if window.lowerBound > 0 {
            let gap = textBetweenTokens(before: window.lowerBound, tokens: tokens, text: text)
            guard !continuesSpelling(tokens[window.lowerBound - 1], across: gap) else { return false }
        }
        guard window.upperBound < tokens.count else { return true }
        let next = tokens[window.upperBound]
        let gap = textBetweenTokens(before: window.upperBound, tokens: tokens, text: text)
        let isPossessiveEnding = next.normalized == "s" && !gap.contains(where: \.isWhitespace)
        return isPossessiveEnding || !continuesSpelling(next, across: gap)
    }

    private func isSpokenCharacter(_ token: Token) -> Bool {
        token.normalized.count == 1
            || DictionaryNumericTokens.numericValue(forCardinal: token.normalized)?.count == 1
    }

    /// Whether the first letter is a word of its own, as in front of a number or of a letter written as a name.
    private func startsWithArticle(_ window: Range<Int>, tokens: [Token]) -> Bool {
        let first = tokens[window.lowerBound]
        let second = tokens[window.lowerBound + 1]
        return first.lexicalClass == .determiner
            && (DictionaryNumericTokens.isNumberToken(second.normalized)
                || (first.raw == first.raw.lowercased() && second.raw != second.raw.lowercased()))
    }

    /// Whether a token next to spelled characters is one more of them, or the other part of a word with an apostrophe.
    private func continuesSpelling(_ neighbor: Token, across gap: String) -> Bool {
        guard gap.allSatisfy(\.isWhitespace) else {
            return gap.allSatisfy(DictionaryTextNormalization.isApostrophe)
        }
        return isSpokenCharacter(neighbor)
            && neighbor.lexicalClass != .determiner && neighbor.lexicalClass != .pronoun
    }

    /// The text between the token at `index` and the one before it.
    func textBetweenTokens(before index: Int, tokens: [Token], text: String) -> String {
        let start = NSMaxRange(tokens[index - 1].range)
        return (text as NSString).substring(
            with: NSRange(location: start, length: max(0, tokens[index].range.location - start))
        )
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
        // Roles of rare short words are often guesses, and some analyzers call a number word a determiner.
        guard token.normalized.count == 1 || lexicon.isCommonWord(token.normalized),
              !DictionaryNumericTokens.isNumberToken(token.normalized) else { return false }
        return switch token.lexicalClass {
        case .pronoun, .determiner, .particle, .preposition, .conjunction: true
        default: false
        }
    }
}
