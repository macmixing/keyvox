/// The rules for correcting words into an entry they sound like. The numbers come from spoken
/// entries heard by both speech engines and from ordinary sentences no entry belongs in.
enum SoundMatchPolicy {
    /// What the words heard are, which decides how close to an entry they must sound.
    enum Evidence {
        /// One word the lexicon lacks.
        case unknownWord
        /// One word the lexicon lists without its phonemes, so their rules guess them.
        case listedWord
        /// Several words, at least one of which the lexicon lacks.
        case wordsWithUnknown
        /// Several known words, at least one of which is not an everyday word.
        case knownWords
        /// Several everyday words, which only become an entry that is written with all of them or all but one.
        case everydayWords
    }

    static let maximumWords = 5
    /// Fewer phonemes than this say too little about what was meant.
    static let minimumPhonemes = 3
    /// The least share of everyday English words in a text. Text in another language stays below it.
    static let minimumEverydayShare = 0.45
    /// Another entry this close makes the match a guess, unless the match sounds exactly the same.
    static let runnerUpMargin = 0.05
    /// What each everyday word takes off the similarity of several words, since it was likely meant.
    static let everydayWordPenalty = 0.05
    /// How much closer than others a word must be that is written in lowercase, to become an ordinary word
    /// with a capital.
    static let lowercasePenalty = 0.08
    /// The same for a word that looks like the plural of an entry, since a name rarely has one.
    static let pluralPenalty = 0.05
    /// The same for a word with a consonant the entry lacks.
    static let consonantPenalty = 0.05
    /// An entry with more phonemes than this is still itself with a consonant or a syllable wrong.
    static let longestShortEntry = 7
    /// One with no more than this is another with a consonant made almost alike, too.
    static let longestVeryShortEntry = 6
    /// The most it costs when a consonant became one made almost alike, as a share of one sound.
    static let largestChangeToAlikeConsonant = 0.25
    /// The least similarity of a word to a shorter entry with one of those wrong.
    static let minimumSimilarityOfShortEntry = 0.95
    /// The largest share of letters it has in common with such an entry when it is another name.
    static let largestLetterSimilarityOfAnotherName = 0.5
    /// The same for a full name with such a consonant beside a short entry of one word.
    static let largestLetterSimilarityOfFullName = 0.6
    /// The most consonants heard wrong in several words.
    static let maximumChangedConsonants = 2
    /// Shorter words than this are in too many others to tell what those are made of.
    static let minimumLettersOfJoinedWord = 4
    /// The least similarity of known words beside words the entry is written with, without those.
    static let knownRestSimilarity = 0.82
    /// The least words of an entry among everyday words that let one more only sound close to it.
    static let minimumEntryWords = 2
    /// Shorter words than this keep a final "s" as part of the word.
    static let minimumLengthWithEnding = 4
    /// How many letters an English ending may add to a word, and take off it first.
    static let longestInflection = 3
    static let lettersDroppedByInflection = 1
    /// The least phonemes of a word long enough for one consonant to tell it from another.
    static let minimumPhonemesOfLongWord = 8
    /// What all its changed consonants may cost together, as a share of one sound: as much as two that became
    /// consonants made almost alike, and less than one that became a different one.
    static let largestConsonantChange = 0.45
    /// The least similarity of the whole words when a consonant changed at all.
    static let minimumSimilarityWithOtherConsonant = 0.84
    /// The least phonemes two long words share at one end for the rest to tell them apart.
    static let minimumSharedPhonemes = 5
    /// What that rest may cost, as a share of one sound, before the two are different words.
    static let largestChangeOfOnePart = 1.0
    /// What all the vowels may cost in a word that has the consonants and the syllables of the other.
    static let largestChangeOfVowels = 1.3
    /// Allows for how fractions are rounded.
    static let tolerance = 1e-5

    /// The least similarity for a match of `phonemeCount` phonemes, or nil when none is enough.
    static func minimumSimilarity(for evidence: Evidence, phonemeCount: Int) -> Double? {
        switch (evidence, phonemeCount) {
        case (.unknownWord, ...4): 0.92
        case (.unknownWord, 5...6): 0.83
        case (.unknownWord, 7...8): 0.80
        case (.unknownWord, _): 0.76
        case (.listedWord, ...4): 0.95
        case (.listedWord, 5...6): 0.935
        case (.listedWord, 7...8): 0.90
        case (.listedWord, _): 0.88
        case (.wordsWithUnknown, ...4): nil
        case (.wordsWithUnknown, 5...6): 0.84
        case (.wordsWithUnknown, 7...8): 0.83
        case (.wordsWithUnknown, _): 0.79
        case (.knownWords, ...4): nil
        case (.knownWords, 5...6): 0.90
        case (.knownWords, 7...8): 0.86
        case (.knownWords, _): 0.82
        case (.everydayWords, ...6): nil
        case (.everydayWords, 7...8): 0.95
        case (.everydayWords, _): 0.92
        }
    }

    /// The least any match can need. Longer matches never need more than shorter ones.
    static func leastSimilarity(for evidence: Evidence) -> Double? {
        minimumSimilarity(for: evidence, phonemeCount: .max)
    }
}
