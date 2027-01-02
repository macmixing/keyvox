import KeyVoxPronunciation

/// Tells a long word from another that shares much of its sound. Hearing a word wrong blurs its vowels and
/// takes a consonant for one made almost alike, here and there. Words of one family, such as names built on
/// the same ending, differ by whole consonants or in one part only.
struct LongWord {
    let spelling: String
    let phonemes: [Phoneme]
    /// Every likely way to say it. The letters of a word the lexicon lacks only allow a guess.
    let readings: [[Phoneme]]

    /// `phonemes` are how it was most likely said, when that is not the first of `readings`.
    init(_ spelling: String, phonemes: [Phoneme]? = nil, readings: [[Phoneme]]) {
        self.spelling = spelling
        self.phonemes = phonemes ?? readings.first ?? []
        self.readings = readings
    }

    func isAnother(than entry: LongWord) -> Bool {
        guard max(phonemes.count, entry.phonemes.count) >= SoundMatchPolicy.minimumPhonemesOfLongWord else { return false }
        let difference = Difference(between: phonemes, and: entry.phonemes)
        return !isMisspelling(of: entry, difference: difference)
            && !hasOnlyOtherVowels(than: entry)
            && (hasOtherConsonants(than: entry, difference: difference) || difference.isInOnePart)
    }

    /// Whether the words are one letter apart. Words of a family often are as well, but then it is the consonant
    /// they start with.
    private func isMisspelling(of entry: LongWord, difference: Difference) -> Bool {
        let first = Array(spelling), second = Array(entry.spelling)
        let start = zip(first, second).prefix { $0 == $1 }.count
        let end = zip(first.reversed(), second.reversed()).prefix { $0 == $1 }.count
        guard abs(first.count - second.count) <= 1, start + end >= max(first.count, second.count) - 1 else { return false }
        return start > 0 || first.count != second.count
            || difference.consonantChange <= SoundMatchPolicy.largestConsonantChange
    }

    /// Whether some way to say both leaves all consonants as they are and the vowels much alike.
    private func hasOnlyOtherVowels(than entry: LongWord) -> Bool {
        readings.contains { reading in
            entry.readings.contains { other in
                let difference = Difference(between: reading, and: other)
                let hasAllSyllables = reading.count(where: \.isVowel) == other.count(where: \.isVowel)
                return difference.consonantChange == 0 && difference.change <= (
                    hasAllSyllables ? SoundMatchPolicy.largestChangeOfVowels : SoundMatchPolicy.largestChangeOfOnePart
                )
            }
        }
    }

    private func hasOtherConsonants(than entry: LongWord, difference: Difference) -> Bool {
        guard difference.consonantChange > 0, consonantLetters != entry.consonantLetters else { return false }
        return difference.consonantChange > SoundMatchPolicy.largestConsonantChange
            || difference.similarity < SoundMatchPolicy.minimumSimilarityWithOtherConsonant
    }

    /// The letter rules may say the same consonants in two ways, beside another vowel or with a silent "h".
    private var consonantLetters: [Character] {
        zip(spelling, " " + spelling).compactMap { letter, previous in
            letter.isLetter && letter != previous && !"aeiouyh".contains(letter) ? letter : nil
        }
    }
}

private extension LongWord {
    struct Difference {
        let change: Double
        let consonantChange: Double
        let similarity: Double
        /// Whether the words share a long part at one end and differ much in the rest.
        let isInOnePart: Bool

        init(between first: [Phoneme], and second: [Phoneme]) {
            let steps = SoundDifference(between: first, and: second).steps
            change = steps.reduce(0) { $0 + $1.cost }
            consonantChange = steps.filter(\.changesConsonant).reduce(0) { $0 + $1.cost }
            similarity = 1 - change / Double(max(first.count, second.count, 1))
            let sharedStart = steps.prefix { $0.cost == 0 }.count
            let sharedEnd = steps.reversed().prefix { $0.cost == 0 }.count
            isInOnePart = max(sharedStart, sharedEnd) >= SoundMatchPolicy.minimumSharedPhonemes
                && change > SoundMatchPolicy.largestChangeOfOnePart
        }
    }
}
