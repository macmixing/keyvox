import KeyVoxPronunciation

extension SoundWindow {
    /// An entry close enough to the words to ask the recording about it.
    struct RecordingCandidate {
        let match: Match
        /// Whether the words are a single known one with more or fewer syllables, which was heard right.
        let isAnotherWord: Bool
        /// Whether the words or the entry are long and one has more syllables. However wrong a long word is heard, its
        /// syllables mostly remain, while words of one family, such as medicines, often differ by one. Only a word
        /// heard in pieces may have lost some.
        let isLongWordWithOtherSyllables: Bool
        /// Whether the words make up a long word that only shares much of its sound with the entry, or lacks some of it.
        let isAnotherLongWord: Bool
    }

    func recordingCandidate(in index: DictionarySoundIndex) -> RecordingCandidate? {
        let least = RecordingCheckPolicy.minimumSimilarity(of: words)
        // An entry of several words may have one of them missing, added, or misheard.
        let mayHoldEntry = index.countOfEntryWords(in: words) >= SoundMatchPolicy.minimumEntryWords
        guard let closest = closest(
            in: index,
            minimumSimilarity: mayHoldEntry ? min(least, RecordingCheckPolicy.minimumSimilarityBesideEntryWords) : least,
            findsRunnerUp: false
        ) else { return nil }
        let heard = longWord(beside: closest, in: index)
        let entry = closest.sound.phonemes
        let missingSyllables = entry.count(where: \.isVowel) - heard.phonemes.count(where: \.isVowel)
        let isLong = max(heard.phonemes.count, entry.count) >= SoundMatchPolicy.minimumPhonemesOfLongWord
        let mayHaveLostSyllables = missingSyllables > 0 && words.count > 1
        let candidate = RecordingCandidate(
            match: match(of: closest, in: index, score: closest.sound.similarity),
            isAnotherWord: missingSyllables != 0 && words.count == 1 && words[0].isListed,
            isLongWordWithOtherSyllables: isLong && missingSyllables != 0 && !mayHaveLostSyllables,
            isAnotherLongWord: isLong && mayHaveLostSyllables
                || heard.isAnother(than: index.longWord(of: closest.phrase.phrase))
        )
        guard closest.sound.similarity < least else { return candidate }
        let (rest, _) = index.rest(of: closest.phrase.phrase, in: words[...])
        return words.count - rest.count >= SoundMatchPolicy.minimumEntryWords ? candidate : nil
    }
}
