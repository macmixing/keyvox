import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

/// Reads the words of one text for sound matching.
struct SoundMatchWordReader {
    private static let capitalizedSpellings = try? CapitalizedSpellings()
    private static let sentenceEnds: Set<Character> = [".", "!", "?", ":", "\n"]
    private static let apostrophe: Character = "'"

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
    private var soundsByWord: [String: Sound] = [:]

    init(text: String, lexicon: PronunciationLexiconProviding, pronouncer: WordPronouncer) {
        self.text = text as NSString
        self.lexicon = lexicon
        self.pronouncer = pronouncer
        hasLowercase = text.contains(where: \.isLowercase)
    }

    mutating func words(from tokens: [DictionaryMatcher.Token]) -> [SoundMatchWord] {
        tokens.indices.map { index in
            let token = tokens[index]
            let gap = index == 0 ? "" : separator(from: tokens[index - 1].range, to: token.range)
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
                isNumber: sound.isNumber,
                takesPart: takesPart(token)
            )
        }
    }

    private func separator(from previous: NSRange, to next: NSRange) -> String {
        let start = previous.location + previous.length
        return text.substring(with: NSRange(location: start, length: max(0, next.location - start)))
    }

    private static func link(across separator: String) -> SoundMatchWord.Link {
        var hasAmpersand = false
        for character in separator {
            switch character {
            case " ", "\u{00A0}", "-", "\u{2010}", "\u{2011}": continue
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
        let isSpelled = hasLowercase && !token.raw.contains(where: \.isLowercase)
        if !isSpelled, pronouncer.isAbbreviation(token.normalized) { return false }
        return !WordEnding.withoutPossessive(token.normalized).contains(Self.apostrophe)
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
        return isMisspelledEverydayWord(word) ? .everyday : .unknown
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
