import Foundation

/// The phonemes of written words: from the lexicon where it has them, and from
/// `LetterSoundRules` otherwise.
public struct WordPronouncer {
    private let lexicon: PronunciationLexiconProviding
    private let rules: LetterSoundRules

    /// Starts the note that ends some lexicon pronunciations.
    private static let note: Substring = "#"
    /// The name of the letter "a". The lexicon has the word instead, and every other letter's name.
    private static let nameOfA: [Phoneme] = [.ey]
    /// The word "&" stands for.
    private static let ampersandWord = "and"
    /// Capitals in a row up to this many letters are read as letters before they are read as a word.
    private static let longestInitialism = 4
    /// The spans that read a name's letters more plainly than English spelling does.
    private static let plainSpans = [3, 2]
    private static let maximumReadings = 8

    public init(lexicon: PronunciationLexiconProviding, rules: LetterSoundRules = .shared) {
        self.lexicon = lexicon
        self.rules = rules
    }

    public var ampersand: [Phoneme] { phonemes(ofWord: Self.ampersandWord) }

    /// The lexicon's phonemes for a normalized word. Nil when it lacks the word or has only a
    /// consonant signature for it, which is a single run of letters no phoneme is written with.
    public func listedPhonemes(for word: String) -> [Phoneme]? {
        guard let pronunciation = lexicon.pronunciation(for: word) else { return nil }
        let symbols = pronunciation.split(separator: PronunciationLexicon.phonemeSeparator)
            .prefix { $0 != Self.note }
        // A signature of one letter looks like a consonant. No word is a consonant alone.
        guard symbols.count > 1 || symbols.first?.count != 1 else { return nil }
        let phonemes = symbols.compactMap { Phoneme(symbol: $0) }
        return phonemes.isEmpty || phonemes.count < symbols.count ? nil : phonemes
    }

    /// Whether the lexicon lists a normalized word of several letters and no vowel. Such an
    /// abbreviation stands for more than one word, so its phonemes do not tell how it was said.
    public func isAbbreviation(_ word: String) -> Bool {
        word.utf8.count > 1 && !Self.hasVowel(word) && lexicon.pronunciation(for: word) != nil
    }

    /// Whether the letter rules read a normalized word the way the lexicon does, or the lexicon lacks it.
    public func isSpelledAsItSounds(_ word: String) -> Bool {
        listedPhonemes(for: word).map { $0 == ruledPhonemes(for: word) } ?? true
    }

    /// How a word of a transcript was most likely said, from how it is `written` and its `normalized`
    /// form. `capitalsAreMeant` tells whether capitals can stand for spelled letters, which they
    /// cannot in a text written only with them.
    public func heardPhonemes(for written: String, normalized: String, capitalsAreMeant: Bool) -> [Phoneme] {
        guard written != normalized || normalized.utf8.contains(where: Self.isDigit) else {
            return phonemes(ofWord: normalized)
        }
        let spelling = Self.withoutAccents(written)
        let parts = WrittenWordParts.split(spelling)
        let isCapitals = capitalsAreMeant && normalized.utf8.count > 1 && parts.count == 1
            && parts[0].kind == .capitals
        if !isCapitals || normalized.utf8.count >= Self.longestInitialism || lexicon.isCommonWord(normalized),
           let listed = listedPhonemes(for: normalized) {
            return listed
        }
        guard capitalsAreMeant, parts.count > 1 || isCapitals else { return phonemes(ofWord: normalized) }
        return Self.joined(parts.compactMap { readings(of: $0).first })
    }

    /// The likely ways to say a dictionary entry, the likeliest first.
    public func readings(ofPhrase phrase: String) -> [[Phoneme]] {
        let words = WrittenWordParts.words(in: Self.withoutAccents(phrase)).map { word in
            word == WrittenWordParts.ampersand ? [ampersand] : readings(ofWord: word)
        }
        return Self.combinations(words)
    }

    /// The normalized words a phrase is written with, including those joined by capitals or digits.
    public static func writtenParts(ofPhrase phrase: String) -> [String] {
        WrittenWordParts.words(in: withoutAccents(phrase)).flatMap { word in
            WrittenWordParts.split(word).map { DictionaryTextNormalization.normalizedToken(String($0.text)) }
        }
    }

    /// Whether every letter of a phrase is said by its name: capitals in a row, and letters without a vowel.
    public static func isAbbreviation(phrase: String) -> Bool {
        let parts = WrittenWordParts.words(in: withoutAccents(phrase)).flatMap(WrittenWordParts.split)
        return parts.contains { $0.kind != .number } && parts.allSatisfy { part in
            part.kind != .word || !hasVowel(part.text.lowercased())
        }
    }

    private func readings(ofWord word: String) -> [[Phoneme]] {
        let parts = WrittenWordParts.split(word)
        var readings = Self.combinations(parts.map(readings(of:)))
        let normalized = DictionaryTextNormalization.normalizedToken(word)
        if let listed = listedPhonemes(for: normalized) {
            readings.append(listed)
        }
        if parts.count > 1, parts.allSatisfy({ $0.kind != .number }), Self.hasVowel(normalized) {
            readings.append(phonemes(ofWord: normalized))
        }
        return Self.distinct(readings)
    }

    private func readings(of part: WrittenWordParts.Part) -> [[Phoneme]] {
        let word = part.text.lowercased()
        switch part.kind {
        case .number:
            guard let spelling = DictionaryNumericTokens.cardinalSpelling(for: word) else { return [] }
            return [spelling.split(separator: " ").flatMap { phonemes(ofWord: String($0)) }]
        case _ where word.utf8.count == 1 || !Self.hasVowel(word):
            return [nameOfLetters(word)]
        case .capitals:
            // The first letter may be named and the rest read as a word.
            let firstNamed = nameOfLetters(word.prefix(1)) + phonemes(ofWord: String(word.dropFirst()))
            guard word.utf8.count <= Self.longestInitialism else { return [phonemes(ofWord: word), firstNamed] }
            let isListed = word.utf8.count == Self.longestInitialism && listedPhonemes(for: word) != nil
            let whole = isListed
                ? [phonemes(ofWord: word), nameOfLetters(word)]
                : [nameOfLetters(word), phonemes(ofWord: word)]
            return word.utf8.count > 2 && Self.hasVowel(word.dropFirst()) ? whole + [firstNamed] : whole
        case .word:
            guard listedPhonemes(for: word) == nil else { return [phonemes(ofWord: word)] }
            let letters = word.filter { $0 != "'" }
            return [phonemes(ofWord: word)] + Self.plainSpans.map { rules.phonemes(for: letters, widestSpan: $0) }
        }
    }

    private func phonemes(ofWord normalized: String) -> [Phoneme] {
        if let listed = listedPhonemes(for: normalized) { return listed }
        let owner = WordEnding.withoutPossessive(normalized)
        if owner != normalized {
            let stem = phonemes(ofWord: owner)
            return stem + WordEnding.phonemes(after: stem.last)
        }
        return ruledPhonemes(for: normalized)
    }

    private func ruledPhonemes(for normalized: String) -> [Phoneme] {
        Self.withoutRepeats(rules.phonemes(for: normalized.filter { $0.isASCII && $0.isLetter }))
    }

    private func nameOfLetters<Letters: StringProtocol>(_ letters: Letters) -> [Phoneme] {
        letters.flatMap { letter in
            letter == "a" ? Self.nameOfA : listedPhonemes(for: String(letter)) ?? rules.phonemes(for: String(letter))
        }
    }

    /// The first reading of every piece, then each other reading of one piece on its own, then the
    /// same other reading of all of them.
    private static func combinations(_ pieces: [[[Phoneme]]]) -> [[Phoneme]] {
        let pieces = pieces.filter { !$0.isEmpty }
        guard !pieces.isEmpty else { return [] }
        let most = pieces.map(\.count).max() ?? 1
        var combinations = [joined(pieces.map { $0[0] })]
        for reading in 1..<max(most, 1) {
            for changed in pieces.indices where reading < pieces[changed].count {
                combinations.append(joined(pieces.indices.map { pieces[$0][$0 == changed ? reading : 0] }))
            }
        }
        for reading in 1..<max(most, 1) {
            combinations.append(joined(pieces.map { $0[min(reading, $0.count - 1)] }))
        }
        return distinct(combinations)
    }

    private static func distinct(_ readings: [[Phoneme]]) -> [[Phoneme]] {
        var seen = Set<[Phoneme]>()
        return Array(readings.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(maximumReadings))
    }

    private static func joined(_ pieces: [[Phoneme]]) -> [Phoneme] {
        withoutRepeats(pieces.flatMap { $0 })
    }

    /// A consonant written twice is said once.
    private static func withoutRepeats(_ phonemes: [Phoneme]) -> [Phoneme] {
        phonemes.reduce(into: []) { kept, phoneme in
            if phoneme.isVowel || kept.last != phoneme { kept.append(phoneme) }
        }
    }

    private static func isDigit(_ byte: UInt8) -> Bool { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) }

    private static func hasVowel<Letters: StringProtocol>(_ letters: Letters) -> Bool {
        letters.contains { "aeiouy".contains($0) }
    }

    private static func withoutAccents(_ text: String) -> String {
        text.utf8.allSatisfy { $0 < 0x80 } ? text : DictionaryTextNormalization.withPlainLetters(
            text.folding(options: .diacriticInsensitive, locale: nil)
        )
    }
}
