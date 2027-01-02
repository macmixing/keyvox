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
        // A consonant the entry lacks tells more when engines write the entry right.
        if isWrittenLikeNoName || index.isFamiliar(phrase), hasOtherConsonants(than: closest) {
            doubt += SoundMatchPolicy.consonantPenalty
        }
        return doubt
    }

    /// Whether a consonant was heard that the entry lacks.
    private func hasOtherConsonants(than closest: Closest) -> Bool {
        !SpokenConsonants(heardPhonemes(without: closest.ending)).areWithin(SpokenConsonants(closest.sound.phonemes))
    }

    /// Whether more was heard wrong than an engine does. A word and a short entry are two names when a consonant,
    /// the first sound, or the number of syllables differs, and when most letters do although its consonants were
    /// heard and it is spelled the way it sounds.
    func hasOtherSounds(than closest: Closest, in index: DictionarySoundIndex) -> Bool {
        let heard = heardPhonemes(without: closest.ending)
        let entry = closest.sound.phonemes
        let changes = SoundDifference(between: heard, and: entry).steps.filter { $0.cost > 0 && $0.changesConsonant }
        guard words.count == 1 else {
            return changes.count > SoundMatchPolicy.maximumChangedConsonants
                || isFullName(beside: closest, changes: changes, in: index)
        }
        guard closest.sound.phonemeCount <= SoundMatchPolicy.longestShortEntry,
              closest.sound.similarity < SoundMatchPolicy.minimumSimilarityOfShortEntry else { return false }
        let isShortest = closest.sound.phonemeCount <= SoundMatchPolicy.longestVeryShortEntry
        return changes.contains { $0.cost > SoundMatchPolicy.largestChangeToAlikeConsonant }
            || isShortest && (!changes.isEmpty || heard.first != entry.first)
            || heard.count(where: \.isVowel) != entry.count(where: \.isVowel)
            || changes.isEmpty && index.isSpelledAsItSounds(closest.phrase.phrase)
                && index.letterSimilarity(of: words[0].normalized, to: closest.phrase.phrase)
                    <= SoundMatchPolicy.largestLetterSimilarityOfAnotherName
    }

    /// Whether words that are all written as names are somebody's full name and not a short entry of one word. After a
    /// first name, a consonant made almost alike tells them apart as well when they are spelled differently.
    private func isFullName(
        beside closest: Closest,
        changes: [SoundDifference.Step],
        in index: DictionarySoundIndex
    ) -> Bool {
        let entry = index.entries[closest.phrase.phrase]
        // Engines write words they do not know with capitals too, so those are no name beside an entry that is none.
        guard words.allSatisfy(\.isWrittenAsName), entry.tokens.count == 1,
              words[0].isOwnName || entry.phrase.contains(where: \.isUppercase),
              closest.sound.phonemes.count <= SoundMatchPolicy.longestShortEntry else { return false }
        return changes.contains { $0.cost > SoundMatchPolicy.largestChangeToAlikeConsonant }
            || !changes.isEmpty && words[0].isOwnName
                && index.letterSimilarity(of: words.map(\.normalized).joined(), to: closest.phrase.phrase)
                    <= SoundMatchPolicy.largestLetterSimilarityOfFullName
    }

    private func heardPhonemes(without ending: WordEnding?) -> [Phoneme] {
        ending == nil ? phonemes : WordEnding.removed(from: phonemes)
    }

    /// Whether the words mean something else that only sounds close to the entry.
    func wasSaidAsItself(beside closest: Closest, in index: DictionarySoundIndex) -> Bool {
        let phrase = closest.phrase.phrase
        let (rest, _) = index.rest(of: phrase, in: words[...])
        if words.contains(where: \.isSpelled) {
            // Abbreviations are one sound apart from each other.
            if index.isSpelled(phrase) { return true }
            if words.count == 1, words[0].normalized.count <= WordPronouncer.longestInitialism { return true }
            if words.contains(where: { $0.isSpelled && $0.isKnown && !index.isPart($0, of: phrase) }) { return true }
            if !rest.isEmpty, rest.count < words.count, rest.allSatisfy(\.isSpelled) { return true }
        }
        // An engine that knows the entry's name would have written it, and not another that it knows too.
        if rest.count == words.count, index.isFamiliar(phrase),
           words.allSatisfy({ $0.isFamiliarName || $0.standing == .everyday }) { return true }
        // Known words with a consonant the entry lacks were meant.
        return words.allSatisfy(\.isMeant) && hasOtherConsonants(than: closest)
    }

    /// Whether the words are a name and an ordinary word beside it, while the entry is one word. They are two words
    /// however they sound. An engine that hears one name as two words may write the first of them with its capital, so
    /// that one must be a name by itself.
    func isNameBesideWord(_ closest: Closest, in index: DictionarySoundIndex) -> Bool {
        let phrase = closest.phrase.phrase
        guard index.entries[phrase].tokens.count == 1,
              let ordinary = words.firstIndex(where: {
                  $0.isLowercase && $0.isKnown && !$0.isFunctionWord && !index.isPart($0, of: phrase)
              }) else { return false }
        return words[..<ordinary].contains(where: \.isOwnName)
            || words[ordinary...].contains(where: \.isWrittenAsName)
    }

    /// The words as one, without an ending the entry lacks.
    func longWord(beside closest: Closest, in index: DictionarySoundIndex) -> LongWord {
        let spelling = words.map(\.normalized).joined()
        return index.longWord(
            heard: closest.ending?.removed(from: spelling) ?? spelling,
            phonemes: heardPhonemes(without: closest.ending)
        )
    }

    /// Whether a single word, or the only one that the lexicon lacks beside everyday words, is not the entry but one
    /// like it.
    func isAnotherWord(beside closest: Closest, in index: DictionarySoundIndex) -> Bool {
        let phrase = closest.phrase.phrase
        let telling = words.filter { $0.standing != .everyday }
        if telling.count == 1, !telling[0].isKnown, index.entries[phrase].tokens.count == 1 {
            let entry = index.longWord(of: phrase)
            let heard = longWord(beside: closest, in: index)
            // An article or a preposition may be a piece of the entry, while any other everyday word was meant.
            let mayBePieces = words.allSatisfy { $0.standing != .everyday || $0.isFunctionWord }
            let isAnother = words.count == 1
                ? heard.isAnother(than: entry)
                : index.longWord(heard: telling[0].normalized, phonemes: telling[0].phonemes).isAnother(than: entry)
                    && (!mayBePieces || heard.isAnother(than: entry))
            if isAnother { return true }
        }
        guard words.count == 1, let word = words.first else { return false }
        // An engine that wrote a rare word would rather have written a name it knows, and one it wrote like
        // no name was meant when it has a consonant the entry lacks.
        return word.standing == .listed
            && (index.isFamiliar(phrase) || word.isLowercase && hasOtherConsonants(than: closest))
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
        guard rest.count < words.count else {
            return closest.sound.similarity == 1 || !endsWithKnownWord(index.spellings[closest.phrase.phrase])
        }
        guard rest.allSatisfy(\.isKnown) else { return true }
        let written = words[..<rest.startIndex] + words[rest.endIndex...]
        let phonemeCount = closest.sound.phonemeCount - written.reduce(0) { $0 + $1.phonemes.count }
        let difference = (1 - closest.sound.similarity) * Double(closest.sound.phonemeCount)
        return difference <= (1 - SoundMatchPolicy.knownRestSimilarity) * Double(phonemeCount)
    }

    /// Whether an entry of one word ends with the last word, a known one, and the words before that are everyday words
    /// that are no form of what the entry adds to it.
    private func endsWithKnownWord(_ spelling: String) -> Bool {
        guard let last = words.last, last.standing == .known, spelling.hasSuffix(last.normalized),
              words.dropLast().allSatisfy({ $0.standing == .everyday }) else { return false }
        let added = String(spelling.dropLast(last.normalized.count))
        return words.count > 2 || !WordEnding.stems(of: words[0].normalized).contains(added)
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
