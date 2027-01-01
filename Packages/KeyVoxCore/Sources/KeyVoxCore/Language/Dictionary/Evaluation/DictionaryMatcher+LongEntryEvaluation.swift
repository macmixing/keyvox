import KeyVoxPronunciation

extension DictionaryMatcher {
    /// Finds an entry too long for scoring. Every word has to be the entry's word or sound the same, which needs
    /// no score: a run of words this long is not said by accident. Of the longest entries that fit, the one the text is
    /// closest to wins, since entries can sound the same.
    func proposeLongEntryReplacement(
        start: Int,
        tokens: [Token],
        text: String,
        stats: inout DebugStats
    ) -> ProposedReplacement? {
        guard !longEntryIndex.isEmpty, start + Self.maximumScoredTokenCount < tokens.count else { return nil }

        let openingSounds = "\(tokens[start].phonetic) \(tokens[start + 1].phonetic)"
        var best: (replacement: ProposedReplacement, fit: LongEntryFit)?
        for entry in longEntryIndex.entries(withOpeningSounds: openingSounds) {
            let end = start + entry.tokens.count
            if let best, end < best.replacement.tokenEndExclusive { break }
            guard end <= tokens.count else { continue }
            stats.attempted += 1

            guard let suffix = suffixOfLongEntry(entry, saidBy: tokens[start..<end]),
                  entry.symbols?.hasSentencePunctuationInside == true
                    || !(start + 1..<end).contains(where: {
                        hasSentenceBoundaryBetween(tokens[$0 - 1], tokens[$0], in: text)
                    }),
                  hasWrittenSymbolEvidence(for: entry, window: start..<end, tokens: tokens, text: text) else {
                continue
            }

            guard let replacement = proposedReplacement(
                entry: entry,
                suffix: suffix,
                window: start..<end,
                tokens: tokens,
                text: text,
                score: 1
            ) else {
                continue
            }
            let fit: LongEntryFit = switch replacement.difference {
            case .none: .written
            case .capitals: .writtenInOtherCapitals
            case .words: zip(tokens[start..<end], entry.tokens).allSatisfy({ $0.normalized == $1 }) ? .spelled : .heard
            }
            if best.map({ fit < $0.fit }) ?? true {
                best = (replacement, fit)
            }
        }
        return best?.replacement
    }

    /// How close the text is to a long entry, closest first.
    private enum LongEntryFit: Int, Comparable {
        case written, writtenInOtherCapitals, spelled, heard

        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// The possessive ending said after the entry, or nil when the words are not the entry.
    private func suffixOfLongEntry(_ entry: CompiledEntry, saidBy window: ArraySlice<Token>) -> String? {
        guard let lastWord = window.last?.normalized, let lastEntryWord = entry.tokens.last,
              zip(window.dropLast(), entry.tokens).allSatisfy({ isSameWord($0.normalized, as: $1) }) else {
            return nil
        }
        // Checked first, because an ending can be lost in the sounds of a word that already ends like it.
        if lastWord != lastEntryWord, lastWord.hasSuffix("'s"),
           isSameWord(String(lastWord.dropLast(2)), as: lastEntryWord) {
            return "'s"
        }
        return isSameWord(lastWord, as: lastEntryWord) ? "" : nil
    }

    private func isSameWord(_ observed: String, as entryWord: String) -> Bool {
        guard observed != entryWord else { return true }
        // An apostrophe is not heard.
        guard withoutApostrophes(observed) != withoutApostrophes(entryWord) else { return true }
        // A number has its own spellings in the index and never stands for a word that only sounds like it.
        guard !DictionaryNumericTokens.isNumberToken(observed),
              !DictionaryNumericTokens.isNumberToken(entryWord) else {
            return false
        }
        if let observedPronunciation = phonemes(of: observed) {
            return observedPronunciation == phonemes(of: entryWord)
                || isPossessive(entryWord, pronounced: observedPronunciation)
        }
        if let entryPronunciation = phonemes(of: entryWord), isPossessive(observed, pronounced: entryPronunciation) {
            return true
        }
        // Without both pronunciations the signatures only compare consonants, which many different words share, so the
        // word has to be a misspelling of the entry's word as well.
        guard scorer.transpositionAwareSimilarity(lhs: observed, rhs: entryWord)
                >= StandardEvaluationPolicy.misspellingSimilarityMinimum else {
            return false
        }
        return encoder.scoringSignature(for: observed, lexicon: lexicon)
            == encoder.scoringSignature(for: entryWord, lexicon: lexicon)
    }

    private func withoutApostrophes(_ word: String) -> String {
        word.filter { $0 != "'" }
    }

    /// Whether `word` is a possessive whose ending adds just its sound to the stem, for the lexicon has no possessives.
    private func isPossessive(_ word: String, pronounced pronunciation: String) -> Bool {
        guard word.hasSuffix("'s"), let stem = phonemes(of: String(word.dropLast(2))) else { return false }
        return ["S", "Z"].contains { pronunciation == stem + PronunciationLexicon.phonemeSeparator + $0 }
    }

    /// The word's pronunciation, unless the lexicon only has its scoring signature, which has no separated phonemes.
    private func phonemes(of word: String) -> String? {
        lexicon.pronunciation(for: word).flatMap { $0.contains(PronunciationLexicon.phonemeSeparator) ? $0 : nil }
    }
}
