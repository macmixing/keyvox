import KeyVoxPronunciation

/// Whether the words say something themselves, so that they only sound like the closest entry.
extension SoundWindow {
    /// How much closer than others the words must be, by how they are written and what they sound like.
    func doubt(about closest: Closest, in index: DictionarySoundIndex) -> Double {
        let phrase = closest.phrase.phrase
        var doubt = closest.ending == .plural ? SoundMatchPolicy.pluralPenalty : 0
        guard words.count == 1, words[0].standing == .unknown else { return doubt }
        let isWrittenLikeNoName = words[0].isLowercase
            && index.entries[phrase].phrase.contains(where: \.isUppercase)
        // An engine would have written an entry that is an ordinary word right.
        if isWrittenLikeNoName, index.isOrdinary(phrase) {
            doubt += SoundMatchPolicy.lowercasePenalty
        }
        // A consonant the entry lacks tells more when the entry is short or a name engines write right.
        let isShort = closest.sound.phonemeCount <= SoundMatchPolicy.longestShortEntry
        if isWrittenLikeNoName || isShort || index.isFamiliar(phrase), hasOtherConsonants(than: closest) {
            doubt += SoundMatchPolicy.consonantPenalty
        }
        return doubt
    }

    /// Whether a consonant was heard that the entry lacks.
    private func hasOtherConsonants(than closest: Closest) -> Bool {
        let heard = closest.ending == nil ? phonemes : phonemes.dropLast()
        return !SpokenConsonants(heard).areWithin(SpokenConsonants(closest.sound.phonemes))
    }

    /// Whether the words mean something else that only sounds close to the entry.
    func wasSaidAsItself(beside closest: Closest, in index: DictionarySoundIndex) -> Bool {
        let phrase = closest.phrase.phrase
        let (rest, _) = index.rest(of: phrase, in: words[...])
        if words.contains(where: \.isSpelled) {
            // Abbreviations are one sound apart from each other.
            if index.isSpelled(phrase) { return true }
            if words.count == 1, words[0].normalized.count < SoundMatchPolicy.minimumSpelledLetters { return true }
            if words.contains(where: { $0.isSpelled && $0.isKnown && !index.isPart($0, of: phrase) }) { return true }
            if !rest.isEmpty, rest.count < words.count, rest.allSatisfy(\.isSpelled) { return true }
        }
        // An engine that knows the entry's name would have written it, and not another that it knows too.
        if rest.count == words.count, index.isFamiliar(phrase),
           words.allSatisfy({ $0.isFamiliarName || $0.standing == .everyday }) { return true }
        // Known words with a consonant the entry lacks were meant.
        return words.allSatisfy(\.isMeant) && hasOtherConsonants(than: closest)
    }

    /// Everyday words say something by themselves, even when they sound exactly like an entry, unless they
    /// are the words it is written with. One of several may be heard wrong.
    func isEverydayText(beside closest: Closest, in index: DictionarySoundIndex) -> Bool {
        guard words.allSatisfy({ $0.standing == .everyday }) else { return false }
        let (rest, partCount) = index.rest(of: closest.phrase.phrase, in: words[...])
        guard !rest.isEmpty else { return false }
        return rest.count > 1 || partCount != 1 || words.count - rest.count < SoundMatchPolicy.minimumEntryWords
    }

    /// An article or a preposition beside a known word belongs to the sentence, so it may complete an
    /// entry only when the words sound like that entry without it or spell a part of it.
    func matchesWithoutFunctionWords(_ closest: Closest, in index: DictionarySoundIndex) -> Bool {
        let phrase = closest.phrase.phrase
        guard !words.contains(where: { $0.standing == .unknown }),
              index.rest(of: phrase, in: words[...]).words.count == words.count else { return true }
        let naming = words.filter { !$0.isFunctionWord || index.isPart($0, of: phrase) }
        guard naming.count < words.count else { return true }
        var window = SoundWindow()
        for word in naming { window.append(word, ampersand: []) }
        return window.match(in: index)?.entry.phrase == index.entries[phrase].phrase
    }

    /// The words an entry is written with sound like it by themselves, so known words beside them
    /// must be close enough without them. A number that is not written in the entry counts something.
    func restMatches(_ closest: Closest, in index: DictionarySoundIndex) -> Bool {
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

    /// Whether the words are another form of the entry's own word with everyday words behind it, such
    /// as a singular before a word that sounds like the ending of its plural.
    func isInflection(of spelling: String) -> Bool {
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
}
