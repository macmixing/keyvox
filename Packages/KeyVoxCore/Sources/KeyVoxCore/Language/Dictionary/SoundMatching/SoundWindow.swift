import KeyVoxPronunciation

/// Consecutive words of the text, and the entry they sound like.
struct SoundWindow {
    struct Match {
        let replacement: String
        let score: Double
    }

    private typealias Closest = (match: SoundAlikeIndex.Match, replacement: String)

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

    private var words: [SoundMatchWord] = []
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
              closest.match.isLikeliestReading,
              closest.replacement.contains(where: \.isUppercase) else { return nil }
        return Match(replacement: closest.replacement, score: 1)
    }

    private func match(in index: DictionarySoundIndex, requirement: Requirement) -> Match? {
        guard let least = SoundMatchPolicy.leastSimilarity(for: requirement.evidence), least + requirement.penalty <= 1,
              mayMatch(in: index, requirement: requirement),
              // An entry below the minimum can still be close enough to make the match a guess.
              let (match, replacement) = closest(
                in: index,
                minimumSimilarity: least + requirement.penalty - SoundMatchPolicy.runnerUpMargin
              ),
              requirement.isMet(by: match.similarity, phonemeCount: match.phonemeCount),
              match.similarity == 1
                || match.similarity - match.runnerUpSimilarity >= SoundMatchPolicy.runnerUpMargin,
              restMatches(match, in: index),
              !isInflection(of: index.spellings[match.phrase]) else { return nil }
        return Match(replacement: replacement, score: match.similarity - requirement.penalty)
    }

    /// The words an entry is written with sound like it by themselves, so known words beside them
    /// must be close enough without them. A number that is not written in the entry counts something.
    private func restMatches(_ match: SoundAlikeIndex.Match, in index: DictionarySoundIndex) -> Bool {
        let (rest, partCount) = index.rest(of: match.phrase, in: words[...])
        // Words that only spell parts of an entry leave its other parts unsaid.
        guard !rest.isEmpty else { return partCount == 0 }
        guard !rest.contains(where: \.isNumber) else { return false }
        guard rest.count < words.count,
              rest.allSatisfy({ $0.standing == .everyday || $0.standing == .known }) else { return true }
        let written = words[..<rest.startIndex] + words[rest.endIndex...]
        let phonemeCount = match.phonemeCount - written.reduce(0) { $0 + $1.phonemes.count }
        let difference = (1 - match.similarity) * Double(match.phonemeCount)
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
    private func closest(in index: DictionarySoundIndex, minimumSimilarity: Double) -> Closest? {
        let whole = index.sounds.closest(to: phonemes[...], minimumSimilarity: minimumSimilarity)
            .map { (match: $0, replacement: index.phrases[$0.phrase]) }
        guard let ending,
              let stem = index.sounds.closest(to: phonemes.dropLast(), minimumSimilarity: minimumSimilarity),
              stem.similarity > (whole?.match.similarity ?? 0) + SoundMatchPolicy.tolerance,
              let replacement = ending.added(to: index.phrases[stem.phrase]) else { return whole }
        return (stem, replacement)
    }
}
