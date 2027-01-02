import KeyVoxPronunciation

/// Consecutive words of the text, and the entry they sound like.
struct SoundWindow {
    struct Match {
        /// The entry in the form to compare the text's symbols and apostrophes with.
        let entry: DictionaryMatcher.CompiledEntry
        /// The entry with the ending the words have.
        let replacement: String
        let score: Double
    }

    private(set) var words: [SoundMatchWord] = []
    private(set) var phonemes: [Phoneme] = []

    mutating func append(_ word: SoundMatchWord, ampersand: [Phoneme]) {
        words.append(word)
        phonemes += ampersand + word.phonemes
    }

    func match(in index: DictionarySoundIndex) -> Match? {
        guard phonemes.count >= SoundMatchPolicy.minimumPhonemes else { return nil }
        guard let requirement = SoundMatchRequirement(words[...]) else {
            return words.first?.standing == .known && words.first?.isWrittenAsName == true ? nameMatch(in: index) : nil
        }
        return match(in: index, requirement: requirement)
    }

    /// Another spelling of a name. A less likely reading of an entry is not enough, since the name
    /// is a word of its own, and neither is an entry without capitals, which is no name.
    private func nameMatch(in index: DictionarySoundIndex) -> Match? {
        guard let closest = closest(in: index, minimumSimilarity: 1),
              closest.phrase.isLikeliestReading,
              closest.ending != .plural,
              closest.replacement.contains(where: \.isUppercase) else { return nil }
        return Match(entry: index.entries[closest.phrase.phrase], replacement: closest.replacement, score: 1)
    }

    private func match(in index: DictionarySoundIndex, requirement: SoundMatchRequirement) -> Match? {
        guard let least = SoundMatchPolicy.leastSimilarity(for: requirement.evidence), least + requirement.penalty <= 1,
              mayMatch(in: index, requirement: requirement),
              // An entry below the minimum can still be close enough to make the match a guess.
              let closest = closest(
                in: index,
                minimumSimilarity: least + requirement.penalty - SoundMatchPolicy.runnerUpMargin
              ) else { return nil }
        let similarity = closest.sound.similarity
        guard requirement.isMet(by: similarity - doubt(about: closest, in: index), phonemeCount: closest.sound.phonemeCount),
              similarity == 1 || similarity - closest.sound.runnerUpSimilarity >= SoundMatchPolicy.runnerUpMargin,
              similarity == 1 || !wasSaidAsItself(beside: closest, in: index) && !hasOtherSounds(than: closest, in: index),
              !isNameBesideWord(closest, in: index),
              !isAnotherWord(beside: closest, in: index),
              !isEverydayText(beside: closest, in: index),
              matchesWithoutFunctionWords(closest, in: index),
              restMatches(closest, in: index),
              !isInflection(of: index.spellings[closest.phrase.phrase]) else { return nil }
        return match(of: closest, in: index, score: similarity - requirement.penalty)
    }

    func match(of closest: Closest, in index: DictionarySoundIndex, score: Double) -> Match {
        let phrase = closest.phrase.phrase
        let entry = words.allSatisfy(\.isKnown)
            ? index.entry(phrase, saidAsKnownWords: words.count)
            : index.entries[phrase]
        return Match(entry: entry, replacement: closest.replacement, score: score)
    }

    /// Whether any entry is close enough, which rules out most words before looking for the closest.
    private func mayMatch(in index: DictionarySoundIndex, requirement: SoundMatchRequirement) -> Bool {
        index.sounds.hasMatch(for: phonemes[...], minimumSimilarity: requirement.minimumSimilarity)
            || ending != nil
            && index.sounds.hasMatch(for: WordEnding.removed(from: phonemes)[...], minimumSimilarity: requirement.minimumSimilarity)
    }
}
