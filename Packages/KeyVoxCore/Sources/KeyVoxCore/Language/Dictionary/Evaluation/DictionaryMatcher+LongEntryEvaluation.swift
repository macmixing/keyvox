import KeyVoxPronunciation

extension DictionaryMatcher {
    /// Finds an entry too long for scoring. Every word has to be the entry's word or sound the same, which needs
    /// no score: a run of words this long is not said by accident.
    func proposeLongEntryReplacement(
        start: Int,
        tokens: [Token],
        text: String,
        stats: inout DebugStats
    ) -> ProposedReplacement? {
        guard !longEntryIndex.isEmpty, start + Self.maximumScoredTokenCount < tokens.count else { return nil }

        let openingSounds = "\(tokens[start].phonetic) \(tokens[start + 1].phonetic)"
        for entry in longEntryIndex.entries(withOpeningSounds: openingSounds) {
            let end = start + entry.tokens.count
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

            return proposedReplacement(
                entry: entry,
                suffix: suffix,
                window: start..<end,
                tokens: tokens,
                text: text,
                score: 1
            )
        }
        return nil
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
        // A number has its own spellings in the index and never stands for a word that only sounds like it.
        guard !DictionaryNumericTokens.isNumberToken(observed),
              !DictionaryNumericTokens.isNumberToken(entryWord) else {
            return false
        }
        if let observedPronunciation = phonemes(of: observed) {
            return observedPronunciation == phonemes(of: entryWord)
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

    /// The word's pronunciation, unless the lexicon only has its scoring signature, which has no separated phonemes.
    private func phonemes(of word: String) -> String? {
        lexicon.pronunciation(for: word).flatMap { $0.contains(PronunciationLexicon.phonemeSeparator) ? $0 : nil }
    }
}
