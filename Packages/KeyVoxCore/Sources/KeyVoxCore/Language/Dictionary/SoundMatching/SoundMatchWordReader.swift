import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

/// Reads the words of one text for sound matching.
struct SoundMatchWordReader {
    private static let sentenceEnds: Set<Character> = [".", "!", "?", "\n"]
    private static let addressMarks: Set<Character> = ["@", "/"]
    private static let apostrophe: Character = "'"
    private static let hyphen: Character = "-"
    private static let period: Character = "."
    private static let nameSeparator = ", "
    private static let functionRoles: Set<LexicalRole> = [
        .determiner, .pronoun, .preposition, .conjunction, .particle, .interjection,
    ]
    private static let greetings = try? GreetingPhrases()
    /// An "ing" said, and written, without its last sound.
    private static let shortenedEnding = "in"
    private static let droppedLetter = "g"

    private struct SoundKey: Hashable {
        let written: String
        let isWrittenAsName: Bool
        let isShortened: Bool
    }

    private struct Sound {
        let standing: SoundMatchWord.Standing
        let phonemes: [Phoneme]
        let isNumber: Bool
    }

    private let lexicon: PronunciationLexiconProviding
    private let pronouncer: WordPronouncer
    private let text: NSString
    /// A text written only in capitals says nothing by them.
    private let hasLowercase: Bool
    private let addresses: [NSRange]
    private var soundsByWord: [SoundKey: Sound] = [:]

    init(text: String, lexicon: PronunciationLexiconProviding, pronouncer: WordPronouncer) {
        self.text = text as NSString
        self.lexicon = lexicon
        self.pronouncer = pronouncer
        hasLowercase = text.contains(where: \.isLowercase)
        addresses = Self.addresses(in: text)
    }

    mutating func words(from tokens: [DictionaryMatcher.Token]) -> [SoundMatchWord] {
        var words: [SoundMatchWord] = []
        var canBeginName = false
        for index in tokens.indices {
            let token = tokens[index]
            let gap = index == 0 ? "" : separator(after: tokens[index - 1].range, to: token.range.location)
            let gapToNext = separator(
                after: token.range,
                to: index + 1 < tokens.count ? tokens[index + 1].range.location : text.length
            )
            let startsSentence = index == 0 || gap.contains(where: Self.sentenceEnds.contains)
            let isWrittenAsName = isWrittenAsName(token, startsSentence: startsSentence)
            let sound = sound(
                of: token,
                isWrittenAsName: isWrittenAsName,
                isShortened: gapToNext.first == Self.apostrophe
            )
            let link = index == 0 ? .apart : Self.link(across: gap)
            let followsName = isWrittenAsName && canBeginName
            let continuesName = followsName
                && (link != .apart || gap.first == Self.period && pronouncer.isAbbreviation(words[index - 1].normalized))
            words.append(SoundMatchWord(
                normalized: token.normalized,
                standing: sound.standing,
                phonemes: sound.phonemes,
                link: link,
                isWrittenAsName: isWrittenAsName,
                isFamiliarName: isWrittenAsName && FamiliarNames.contains(token.normalized),
                isOwnName: isWrittenAsName
                    && (FamiliarNames.contains(token.normalized) || FirstNames.contains(token.normalized)),
                isLowercase: hasLowercase && !token.raw.contains(where: \.isUppercase),
                continuesName: continuesName,
                specifiesName: followsName && gap == Self.nameSeparator
                    && RegionNames.begin(text.substring(from: token.range.location)),
                isFunctionWord: isFunctionWord(token, standing: sound.standing),
                isSpelled: isSpelled(token),
                isNumber: sound.isNumber,
                takesPart: takesPart(token)
            ))
            canBeginName = (isWrittenAsName || startsSentence && isFirstName(token, standing: sound.standing))
                && !NameTitles.contains(token.normalized)
        }
        return words
    }

    private func separator(after previous: NSRange, to end: Int) -> String {
        let start = previous.location + previous.length
        return text.substring(with: NSRange(location: start, length: max(0, end - start)))
    }

    private static func link(across separator: String) -> SoundMatchWord.Link {
        if separator.count == 1, separator.first == hyphen { return .hyphenated }
        var hasAmpersand = false
        for character in separator {
            switch character {
            case " ", hyphen: continue
            case "&" where !hasAmpersand: hasAmpersand = true
            default: return .apart
            }
        }
        return hasAmpersand ? .joinedByAmpersand : .joined
    }

    private func isWrittenAsName(_ token: DictionaryMatcher.Token, startsSentence: Bool) -> Bool {
        // The pronoun is always written with a capital.
        guard token.raw.first?.isUppercase == true, token.lexicalClass != .pronoun else { return false }
        return !startsSentence && hasLowercase
            || FamiliarNames.contains(token.normalized)
    }

    /// Whether the first word of a sentence, which has a capital either way, is somebody's name. Many first names
    /// are words for something else as well.
    private func isFirstName(_ token: DictionaryMatcher.Token, standing: SoundMatchWord.Standing) -> Bool {
        hasLowercase && token.raw.first?.isUppercase == true
            && (standing == .unknown || token.lexicalClass == .noun && FirstNames.contains(token.normalized))
    }

    /// Whether an English speaker greets, thanks, or leaves somebody with the word. The common words leave out some.
    static func isGreeting(_ word: String) -> Bool {
        greetings?.startsWithPhrase(word) ?? false
    }

    private func isFunctionWord(_ token: DictionaryMatcher.Token, standing: SoundMatchWord.Standing) -> Bool {
        switch standing {
        case .everyday: token.lexicalClass.map(Self.functionRoles.contains) ?? false
        case .known: Self.isGreeting(token.normalized)
        case .listed, .unknown: false
        }
    }

    private func takesPart(_ token: DictionaryMatcher.Token) -> Bool {
        if token.normalized.contains(where: \.isNumber) { return false }
        if addresses.contains(where: { NSLocationInRange(token.range.location, $0) }) { return false }
        if !isSpelled(token), WordPronouncer.isAbbreviation(phrase: token.normalized) { return false }
        return !WordEnding.withoutPossessive(token.normalized).contains(Self.apostrophe)
    }

    /// Capitals say nothing in a text written only with them.
    private func isSpelled(_ token: DictionaryMatcher.Token) -> Bool {
        let letters = WordEnding.withoutPossessive(token.raw)
        return hasLowercase && letters.utf8.count > 1 && !letters.contains(where: \.isLowercase)
    }

    /// The email addresses, web addresses, file names, and paths of a text.
    private static func addresses(in text: String) -> [NSRange] {
        text.split(whereSeparator: \.isWhitespace).filter { part in
            part.contains(where: addressMarks.contains)
                || zip(part, part.dropFirst()).contains { $0 == "." && ($1.isLetter || $1.isNumber) }
        }
        .map { NSRange($0.startIndex..<$0.endIndex, in: text) }
    }

    private mutating func sound(
        of token: DictionaryMatcher.Token,
        isWrittenAsName: Bool,
        isShortened: Bool
    ) -> Sound {
        let isShortened = isShortened && token.normalized.hasSuffix(Self.shortenedEnding)
        let key = SoundKey(written: token.raw, isWrittenAsName: isWrittenAsName, isShortened: isShortened)
        if let sound = soundsByWord[key] { return sound }
        let sound = Sound(
            standing: standing(
                of: isShortened ? token.normalized + Self.droppedLetter : token.normalized,
                isCapitalized: token.raw.contains(where: \.isUppercase),
                isWrittenAsName: isWrittenAsName
            ),
            phonemes: pronouncer.heardPhonemes(
                for: token.raw,
                normalized: token.normalized,
                capitalsAreMeant: hasLowercase
            ),
            isNumber: DictionaryNumericTokens.isNumberToken(token.normalized)
        )
        soundsByWord[key] = sound
        return sound
    }

    private func standing(
        of normalized: String,
        isCapitalized: Bool,
        isWrittenAsName: Bool
    ) -> SoundMatchWord.Standing {
        let word = WordEnding.withoutPossessive(normalized)
        if lexicon.isCommonWord(word) { return .everyday }
        if let phonemes = pronouncer.listedPhonemes(for: word) {
            // The common words leave out the words of one letter, which are said as one sound.
            return word.count == 1 && phonemes.count == 1 ? .everyday : .known
        }
        // An engine that writes an everyday word as a name heard a name it does not know.
        if lexicon.isWellKnownWord(word) { return isWrittenAsName ? .listed : .known }
        if lexicon.isListedWord(word) { return .listed }
        if isMisspelledEverydayWord(word) { return .everyday }
        if isFormOfKnownWord(word) { return .known }
        // Capitals make a new name of two words, not a new word.
        return !isCapitalized && joinsKnownWords(word) ? .listed : .unknown
    }

    private func joinsKnownWords(_ word: String) -> Bool {
        let shortest = SoundMatchPolicy.minimumLettersOfJoinedWord
        guard word.count >= 2 * shortest else { return false }
        return (shortest...(word.count - shortest)).contains { length in
            pronouncer.listedPhonemes(for: String(word.prefix(length))) != nil
                && pronouncer.listedPhonemes(for: String(word.dropFirst(length))) != nil
        }
    }

    private func isFormOfKnownWord(_ word: String) -> Bool {
        WordEnding.verbStems(of: word).contains { pronouncer.listedPhonemes(for: $0) != nil }
    }

    /// Two neighboring letters in the wrong order.
    private func isMisspelledEverydayWord(_ word: String) -> Bool {
        var letters = Array(word.utf8)
        return letters.indices.dropLast().contains { index in
            letters.swapAt(index, index + 1)
            defer { letters.swapAt(index, index + 1) }
            return lexicon.isCommonWord(String(decoding: letters, as: UTF8.self))
        }
    }
}
