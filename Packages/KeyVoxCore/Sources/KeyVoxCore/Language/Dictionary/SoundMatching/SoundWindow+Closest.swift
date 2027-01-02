import KeyVoxPronunciation

extension SoundWindow {
    struct Closest {
        let sound: SoundAlikeIndex.Match
        let phrase: SoundAlikeIndex.Candidate
        let replacement: String
        let ending: WordEnding?
    }

    /// The closest entry to the words as they are, or to them without an "s" ending when that is closer.
    /// Only a match that has to stand out from the other entries needs the runner-up.
    func closest(in index: DictionarySoundIndex, minimumSimilarity: Double, findsRunnerUp: Bool = true) -> Closest? {
        guard phonemes.count >= SoundMatchPolicy.minimumPhonemes else { return nil }
        let spelling = words.map(\.normalized).joined()
        let whole = index.sounds.closest(
            to: phonemes[...],
            minimumSimilarity: minimumSimilarity,
            findsRunnerUp: findsRunnerUp
        )
        if let ending,
           let stem = index.sounds.closest(
            to: WordEnding.removed(from: phonemes)[...],
            minimumSimilarity: findsRunnerUp ? minimumSimilarity : max(minimumSimilarity, whole?.similarity ?? 0),
            findsRunnerUp: findsRunnerUp
           ),
           stem.similarity > (whole?.similarity ?? 0) + SoundMatchPolicy.tolerance,
           let phrase = index.closestSpelling(to: ending.removed(from: spelling), among: stem.candidates) {
            let entry = index.entries[phrase.phrase]
            guard ending != .plural || canBePlural(entry) else { return nil }
            if let replacement = ending.added(to: entry.phrase) {
                return Closest(sound: stem, phrase: phrase, replacement: replacement, ending: ending)
            }
        }
        guard let whole, let phrase = index.closestSpelling(to: spelling, among: whole.candidates) else { return nil }
        let entry = index.entries[phrase.phrase]
        // Any other entry would lose what the ending of a possessive says.
        guard ending != .possessive || WordEnding.isPossessive(entry.phrase)
                || index.spellings[phrase.phrase] == spelling.filter(\.isLetter) else { return nil }
        guard isPlural(of: entry, pronounced: whole.phonemes) else {
            return Closest(sound: whole, phrase: phrase, replacement: entry.phrase, ending: nil)
        }
        guard canBePlural(entry), let replacement = WordEnding.plural.added(to: entry.phrase) else { return nil }
        return Closest(sound: whole, phrase: phrase, replacement: replacement, ending: .plural)
    }

    /// A plural ending cannot follow a symbol, and is not to be lost either.
    private func canBePlural(_ entry: DictionaryMatcher.CompiledEntry) -> Bool {
        entry.symbols?.trailing.isEmpty ?? true
    }

    /// The "s" ending of the last word.
    var ending: WordEnding? {
        guard let last = words.last,
              last.normalized.count >= SoundMatchPolicy.minimumLengthWithEnding else { return nil }
        return WordEnding(of: last.normalized, phonemes: last.phonemes)
    }

    /// Whether the last word is the plural of a word that ends with the same letter as `entry`, although all of it
    /// sounds like the entry. Letter rules can leave out a consonant before the ending.
    private func isPlural(of entry: DictionaryMatcher.CompiledEntry, pronounced phonemes: [Phoneme]) -> Bool {
        guard let last = words.last, WordEnding.isPluralSpelling(last.normalized) else { return false }
        return phonemes.last != .s && phonemes.last != .z
            && last.normalized.dropLast().last == entry.normalizedPhrase.last
    }
}
