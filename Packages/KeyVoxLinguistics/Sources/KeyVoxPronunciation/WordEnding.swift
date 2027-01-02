/// The "s" English adds to a word for its plural or possessive, as it is written and said, and the
/// stems of words written with an English ending.
public enum WordEnding: Sendable {
    case plural
    case possessive

    static let possessiveSuffix = "'s"
    private static let pluralSuffix = "s"
    private static let pluralSuffixAfterHiss = "es"
    private static let hissSpellings = ["x", "z", "ch", "sh"]
    private static let pluralSuffixForY = "ies"
    private static let verbSuffixes = ["ed", "ing"]

    /// The ending a normalized word is written with, if it is also said with the sound of one.
    public init?(of word: String, phonemes: [Phoneme]) {
        guard let last = phonemes.last, last == .s || last == .z else { return nil }
        if word.hasSuffix(Self.possessiveSuffix) {
            self = .possessive
        } else if Self.isPluralSpelling(word) {
            self = .plural
        } else {
            return nil
        }
    }

    /// `phrase` with the ending, or as it is when it is a possessive itself. Nil for the plural of a
    /// phrase that ends in "s" already, which may be a plural itself.
    public func added(to phrase: String) -> String? {
        switch self {
        case .possessive:
            return Self.isPossessive(phrase) ? phrase : phrase + Self.possessiveSuffix
        case .plural:
            guard let last = phrase.last, !Self.pluralSuffix.contains(last.lowercased()) else { return nil }
            // A name keeps its "y".
            let word = phrase.split(separator: " ").last ?? ""
            if last == "y", word == word.lowercased(), let before = phrase.dropLast().last, !"aeiou".contains(before) {
                return phrase.dropLast() + Self.pluralSuffixForY
            }
            return phrase + (Self.hissSpellings.contains(where: phrase.lowercased().hasSuffix)
                ? Self.pluralSuffixAfterHiss
                : Self.pluralSuffix)
        }
    }

    /// `word` without the letters of the ending.
    public func removed(from word: String) -> String {
        switch self {
        case .possessive: Self.withoutPossessive(word)
        case .plural: String(word.dropLast(Self.pluralSuffix.count))
        }
    }

    /// The phonemes of a word without those of the ending.
    public static func removed(from phonemes: [Phoneme]) -> [Phoneme] {
        let longer = phonemes.dropLast(2)
        return phonemes.suffix(2) == self.phonemes(after: longer.last) ? Array(longer) : phonemes.dropLast()
    }

    /// The words `word` is a plural or possessive of, going by its letters.
    public static func stems(of word: String) -> [String] {
        func stem(without suffix: String, adding letters: String = "") -> String? {
            word.hasSuffix(suffix) ? word.dropLast(suffix.count) + letters : nil
        }
        return [
            stem(without: possessiveSuffix),
            stem(without: pluralSuffix),
            stem(without: pluralSuffixAfterHiss),
            stem(without: pluralSuffixForY, adding: "y"),
        ].compactMap { $0 }
    }

    /// The verbs `word` is a past or "ing" form of, going by its letters: the stem as it is, with the
    /// "e" the ending replaced, and without the consonant it doubled.
    public static func verbStems(of word: String) -> [String] {
        guard let suffix = verbSuffixes.first(where: word.hasSuffix) else { return [] }
        let stem = String(word.dropLast(suffix.count))
        var stems = [stem + "e"]
        // A verb in "e" takes only the "d".
        if stem.last != suffix.first { stems.append(stem) }
        if stem.count > 1, stem.last == stem.dropLast().last { stems.append(String(stem.dropLast())) }
        return stems
    }

    /// Whether a normalized word ends with the letter of a plural.
    public static func isPluralSpelling(_ word: String) -> Bool {
        word.hasSuffix(pluralSuffix) && !word.hasSuffix("ss")
    }

    /// Whether a written phrase ends like a possessive, with either kind of apostrophe.
    public static func isPossessive(_ phrase: String) -> Bool {
        DictionaryTextNormalization.normalizedPhrase(phrase).hasSuffix(possessiveSuffix)
    }

    public static func withoutPossessive(_ word: String) -> String {
        word.hasSuffix(possessiveSuffix) ? String(word.dropLast(possessiveSuffix.count)) : word
    }

    /// What the ending sounds like after a word's last phoneme.
    static func phonemes(after last: Phoneme?) -> [Phoneme] {
        switch last {
        case .s, .z, .sh, .zh, .ch, .jh: [.ih, .z]
        case .p, .t, .k, .f, .th: [.s]
        default: [.z]
        }
    }
}
