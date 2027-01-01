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

    struct Closest {
        let sound: SoundAlikeIndex.Match
        let phrase: SoundAlikeIndex.Candidate
        let replacement: String
        let ending: WordEnding?
    }

    /// How close words must sound to an entry, by what they are.
    private struct Requirement {
        let evidence: SoundMatchPolicy.Evidence
        var penalty = 0.0

        /// Nil for a single word that is known, which was said as itself.
        init?(_ words: ArraySlice<SoundMatchWord>) {
            guard words.count > 1 else {
                switch words.first?.standing {
                case .unknown: evidence = .unknownWord
                case .listed: evidence = .listedWord
                case .everyday, .known, nil: return nil
                }
                return
            }
            let everydayWordCount = words.count { $0.standing == .everyday }
            guard everydayWordCount < words.count else {
                evidence = .everydayWords
                return
            }
            evidence = words.contains { $0.standing == .unknown } ? .wordsWithUnknown : .knownWords
            penalty = Double(everydayWordCount) * SoundMatchPolicy.everydayWordPenalty
        }

        func minimumSimilarity(phonemeCount: Int) -> Double? {
            SoundMatchPolicy.minimumSimilarity(for: evidence, phonemeCount: phonemeCount)
                .map { $0 + penalty - SoundMatchPolicy.tolerance }
        }

        func isMet(by similarity: Double, phonemeCount: Int) -> Bool {
            minimumSimilarity(phonemeCount: phonemeCount).map { similarity >= $0 } ?? false
        }
    }

    private(set) var words: [SoundMatchWord] = []
    private var phonemes: [Phoneme] = []

    mutating func append(_ word: SoundMatchWord, ampersand: [Phoneme]) {
        words.append(word)
        phonemes += ampersand + word.phonemes
    }

    func match(in index: DictionarySoundIndex) -> Match? {
        guard phonemes.count >= SoundMatchPolicy.minimumPhonemes else { return nil }
        guard let requirement = Requirement(words[...]) else {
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

    private func match(in index: DictionarySoundIndex, requirement: Requirement) -> Match? {
        guard let least = SoundMatchPolicy.leastSimilarity(for: requirement.evidence), least + requirement.penalty <= 1,
              mayMatch(in: index, requirement: requirement),
              // An entry below the minimum can still be close enough to make the match a guess.
              let closest = closest(
                in: index,
                minimumSimilarity: least + requirement.penalty - SoundMatchPolicy.runnerUpMargin
              ) else { return nil }
        let similarity = closest.sound.similarity
        guard requirement.isMet(by: similarity, phonemeCount: closest.sound.phonemeCount),
              similarity == 1 || similarity - closest.sound.runnerUpSimilarity >= SoundMatchPolicy.runnerUpMargin,
              similarity == 1 || !wasSaidAsItself(beside: closest, in: index),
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

    /// Abbreviations are one sound apart from each other, everyday words say something by themselves,
    /// and known words with a consonant the entry lacks were meant, so none is the entry heard wrong.
    private func wasSaidAsItself(beside closest: Closest, in index: DictionarySoundIndex) -> Bool {
        if words.contains(where: \.isSpelled) {
            if index.isSpelled(closest.phrase.phrase) { return true }
            if words.count == 1, words[0].normalized.count < SoundMatchPolicy.minimumSpelledLetters { return true }
            let (rest, _) = index.rest(of: closest.phrase.phrase, in: words[...])
            if !rest.isEmpty, rest.count < words.count, rest.allSatisfy(\.isSpelled) { return true }
        }
        guard words.allSatisfy(\.isMeant) else { return false }
        if words.allSatisfy({ $0.standing == .everyday }) {
            let (rest, partCount) = index.rest(of: closest.phrase.phrase, in: words[...])
            guard rest.count == 1, partCount == 1,
                  words.count - rest.count >= SoundMatchPolicy.minimumEntryWords else { return true }
        }
        let heard = closest.ending == nil ? phonemes : phonemes.dropLast()
        return !SpokenConsonants(heard).areWithin(SpokenConsonants(closest.sound.phonemes))
    }

    /// The words an entry is written with sound like it by themselves, so known words beside them
    /// must be close enough without them. A number that is not written in the entry counts something.
    private func restMatches(_ closest: Closest, in index: DictionarySoundIndex) -> Bool {
        let (rest, partCount) = index.rest(of: closest.phrase.phrase, in: words[...])
        // Words that only spell parts of an entry leave its other parts unsaid.
        guard !rest.isEmpty else { return partCount == 0 }
        guard !rest.contains(where: \.isNumber) else { return false }
        guard rest.count < words.count,
              rest.allSatisfy(\.isKnown) else { return true }
        let written = words[..<rest.startIndex] + words[rest.endIndex...]
        let phonemeCount = closest.sound.phonemeCount - written.reduce(0) { $0 + $1.phonemes.count }
        let difference = (1 - closest.sound.similarity) * Double(closest.sound.phonemeCount)
        return difference <= (1 - SoundMatchPolicy.knownRestSimilarity) * Double(phonemeCount)
    }

    /// Whether any entry is close enough, which rules out most words before looking for the closest.
    private func mayMatch(in index: DictionarySoundIndex, requirement: Requirement) -> Bool {
        index.sounds.hasMatch(for: phonemes[...], minimumSimilarity: requirement.minimumSimilarity)
            || ending != nil
            && index.sounds.hasMatch(for: phonemes.dropLast(), minimumSimilarity: requirement.minimumSimilarity)
    }

    /// The "s" ending of the last word.
    private var ending: WordEnding? {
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

    /// Whether the words are another form of the entry's own word with everyday words behind it, such
    /// as a singular before a word that sounds like the ending of its plural.
    private func isInflection(of spelling: String) -> Bool {
        var heard = words[...]
        while heard.count > 1, heard.last?.standing == .everyday {
            heard.removeLast()
            let word = heard.map(\.normalized).joined()
            let shared = word.commonPrefix(with: spelling).count
            if spelling.count - shared <= min(SoundMatchPolicy.longestInflection, shared),
               word.count - shared <= SoundMatchPolicy.lettersDroppedByInflection {
                return true
            }
        }
        return false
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
            to: phonemes.dropLast(),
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
}
