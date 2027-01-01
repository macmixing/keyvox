extension SoundWindow {
    /// The closest entry, when it is close enough to ask the recording about it.
    func recordingCandidate(in index: DictionarySoundIndex) -> Match? {
        let least = RecordingCheckPolicy.minimumSimilarity(of: words)
        // An entry of several words may have one of them missing, added, or misheard.
        let mayHoldEntry = index.countOfEntryWords(in: words) >= SoundMatchPolicy.minimumEntryWords
        guard let closest = closest(
            in: index,
            minimumSimilarity: mayHoldEntry ? min(least, RecordingCheckPolicy.minimumSimilarityBesideEntryWords) : least,
            findsRunnerUp: false
        ) else { return nil }
        let match = match(of: closest, in: index, score: closest.sound.similarity)
        guard match.score < least else { return match }
        let (rest, _) = index.rest(of: closest.phrase.phrase, in: words[...])
        return words.count - rest.count >= SoundMatchPolicy.minimumEntryWords ? match : nil
    }
}
