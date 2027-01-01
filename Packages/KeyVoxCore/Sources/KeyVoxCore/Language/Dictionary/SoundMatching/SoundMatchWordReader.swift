import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

/// Reads the words of one text for sound matching.
struct SoundMatchWordReader {
    private static let capitalizedSpellings = try? CapitalizedSpellings()
    private static let sentenceEnds: Set<Character> = [".", "!", "?", ":", "\n"]
    private static let addressMarks: Set<Character> = ["@", "/", "\\", "_"]
    private static let apostrophe: Character = "'"
    private static let hyphens: Set<Character> = ["-", "\u{2010}", "\u{2011}"]
    private static let possessiveLetter = "s"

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
    private var soundsByWord: [String: Sound] = [:]

    init(text: String, lexicon: PronunciationLexiconProviding, pronouncer: WordPronouncer) {
        self.text = text as NSString
        self.lexicon = lexicon
        self.pronouncer = pronouncer
        hasLowercase = text.contains(where: \.isLowercase)
        addresses = Self.addresses(in: text)
    }

    mutating func words(from tokens: [DictionaryMatcher.Token]) -> [SoundMatchWord] {
        tokens.indices.map { index in
            let token = tokens[index]
            let gap = index == 0 ? "" : separator(from: tokens[index - 1].range, to: token.range)
            let next = index + 1 < tokens.count ? tokens[index + 1] : nil
            let gapToNext = next.map { separator(from: token.range, to: $0.range) } ?? ""
            let isPartOfContraction = Self.isApostrophe(gap)
                || Self.isApostrophe(gapToNext) && next?.normalized != Self.possessiveLetter
            let sound = sound(of: token)
            return SoundMatchWord(
                normalized: token.normalized,
                standing: sound.standing,
                phonemes: sound.phonemes,
                link: index == 0 ? .apart : Self.link(across: gap),
                isWrittenAsName: isWrittenAsName(
                    token,
                    startsSentence: index == 0 || gap.contains(where: Self.sentenceEnds.contains)
                ),
                isSpelled: isSpelled(token),
                isNumber: sound.isNumber,
                takesPart: !isPartOfContraction && takesPart(token)
            )
        }
    }

    private func separator(from previous: NSRange, to next: NSRange) -> String {
        let start = previous.location + previous.length
        return text.substring(with: NSRange(location: start, length: max(0, next.location - start)))
    }

    /// Whether two words are one that is written with a typographic apostrophe.
    private static func isApostrophe(_ separator: String) -> Bool {
        separator.count == 1 && separator.allSatisfy(DictionaryTextNormalization.isApostrophe)
    }

    private static func link(across separator: String) -> SoundMatchWord.Link {
        if separator.count == 1, separator.allSatisfy(hyphens.contains) { return .hyphenated }
        var hasAmpersand = false
        for character in separator {
            switch character {
            case " ", "\u{00A0}": continue
            case _ where hyphens.contains(character): continue
            case "&" where !hasAmpersand: hasAmpersand = true
            default: return .apart
            }
        }
        return hasAmpersand ? .joinedByAmpersand : .joined
    }

    private func isWrittenAsName(_ token: DictionaryMatcher.Token, startsSentence: Bool) -> Bool {
        guard token.raw.first?.isUppercase == true else { return false }
        return !startsSentence && hasLowercase
            || Self.capitalizedSpellings?.spelling(of: token.normalized) != nil
    }

    private func takesPart(_ token: DictionaryMatcher.Token) -> Bool {
        if token.normalized.contains(where: \.isNumber) { return false }
        if addresses.contains(where: { NSLocationInRange(token.range.location, $0) }) { return false }
        if !isSpelled(token), pronouncer.isAbbreviation(token.normalized) { return false }
        return !WordEnding.withoutPossessive(token.normalized).contains(Self.apostrophe)
    }

    /// Capitals say nothing in a text written only with them.
    private func isSpelled(_ token: DictionaryMatcher.Token) -> Bool {
        hasLowercase && token.normalized.utf8.count > 1 && !token.raw.contains(where: \.isLowercase)
    }

    /// The email addresses, web addresses, file names, and paths of a text.
    private static func addresses(in text: String) -> [NSRange] {
        text.split(whereSeparator: \.isWhitespace).filter { part in
            part.contains(where: addressMarks.contains)
                || zip(part, part.dropFirst()).contains { $0 == "." && ($1.isLetter || $1.isNumber) }
        }
        .map { NSRange($0.startIndex..<$0.endIndex, in: text) }
    }

    private mutating func sound(of token: DictionaryMatcher.Token) -> Sound {
        if let sound = soundsByWord[token.raw] { return sound }
        let sound = Sound(
            standing: standing(of: token.normalized),
            phonemes: pronouncer.heardPhonemes(
                for: token.raw,
                normalized: token.normalized,
                capitalsAreMeant: hasLowercase
            ),
            isNumber: DictionaryNumericTokens.isNumberToken(token.normalized)
        )
        soundsByWord[token.raw] = sound
        return sound
    }

    private func standing(of normalized: String) -> SoundMatchWord.Standing {
        let word = WordEnding.withoutPossessive(normalized)
        if lexicon.isCommonWord(word) { return .everyday }
        if let phonemes = pronouncer.listedPhonemes(for: word) {
            // The common words leave out the words of one letter, which are said as one sound.
            return word.count == 1 && phonemes.count == 1 ? .everyday : .known
        }
        guard lexicon.pronunciation(for: word) == nil else { return .listed }
        if isMisspelledEverydayWord(word) { return .everyday }
        return isFormOfKnownWord(word) ? .known : .unknown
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
