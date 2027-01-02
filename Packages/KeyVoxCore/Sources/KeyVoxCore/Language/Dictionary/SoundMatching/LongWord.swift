import KeyVoxPronunciation

/// Tells a long word from another that shares much of its sound. Hearing a word wrong blurs its vowels and
/// takes a consonant for one made almost alike, here and there. Words of one family, such as names built on
/// the same ending, differ by whole consonants or in one part only.
struct LongWord {
    let spelling: String
    let phonemes: [Phoneme]

    func isAnother(than entry: LongWord) -> Bool {
        guard max(phonemes.count, entry.phonemes.count) >= SoundMatchPolicy.minimumPhonemesOfLongWord else { return false }
        let steps = SoundDifference(between: phonemes, and: entry.phonemes).steps
        let change = steps.reduce(0) { $0 + $1.cost }
        let consonantChange = steps.filter(\.changesConsonant).reduce(0) { $0 + $1.cost }
        if consonantChange > 0, consonantLetters != entry.consonantLetters {
            let similarity = 1 - change / Double(max(phonemes.count, entry.phonemes.count))
            if consonantChange > SoundMatchPolicy.largestConsonantChange
                || similarity < SoundMatchPolicy.minimumSimilarityWithOtherConsonant { return true }
        }
        guard let first = steps.firstIndex(where: { $0.cost > 0 }),
              let last = steps.lastIndex(where: { $0.cost > 0 }) else { return false }
        return max(first, steps.count - 1 - last) >= SoundMatchPolicy.minimumSharedPhonemes
            && change > SoundMatchPolicy.largestChangeOfOnePart
    }

    /// The letter rules may say the same consonants in two ways, beside another vowel or with a silent "h".
    private var consonantLetters: [Character] {
        zip(spelling, " " + spelling).compactMap { letter, previous in
            letter.isLetter && letter != previous && !"aeiouyh".contains(letter) ? letter : nil
        }
    }
}
