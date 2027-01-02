import KeyVoxPronunciation

extension SoundWindow {
    /// An entry close enough to the words to ask the recording about it.
    struct RecordingCandidate {
        let match: Match
        /// Whether the words are a single known one with more or fewer syllables, which was heard right.
        let isAnotherWord: Bool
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
        let candidate = RecordingCandidate(
            match: match(of: closest, in: index, score: closest.sound.similarity),
            isAnotherWord: words.count == 1 && words[0].isListed && !hasAsManySyllables(as: closest.sound.phonemes)
        )
        guard closest.sound.similarity < least else { return candidate }
        let (rest, _) = index.rest(of: closest.phrase.phrase, in: words[...])
        return words.count - rest.count >= SoundMatchPolicy.minimumEntryWords ? candidate : nil
    }

    private func hasAsManySyllables(as entry: [Phoneme]) -> Bool {
        words.reduce(0) { $0 + $1.phonemes.count(where: \.isVowel) } == entry.count(where: \.isVowel)
    }
}
