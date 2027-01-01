/// The "s" English adds to a word for its plural or possessive, as it is written and said.
public enum WordEnding: Sendable {
    case plural
    case possessive

    static let possessiveSuffix = "'s"
    private static let pluralSuffix = "s"
    private static let pluralSuffixAfterHiss = "es"
    private static let pluralSuffixForY = "ies"

    /// The ending a normalized word is written with, if it is also said with the sound of one.
    public init?(of word: String, phonemes: [Phoneme]) {
        guard let last = phonemes.last, last == .s || last == .z else { return nil }
        if word.hasSuffix(Self.possessiveSuffix) {
            self = .possessive
        } else if word.hasSuffix(Self.pluralSuffix), !word.hasSuffix("ss") {
            self = .plural
        } else {
            return nil
        }
    }

    /// `phrase` with the ending, or nil for the plural of a phrase that ends in "s" already, which
    /// may be a plural itself.
    public func added(to phrase: String) -> String? {
        switch self {
        case .possessive: return phrase + Self.possessiveSuffix
        case .plural:
            guard let last = phrase.last, !Self.pluralSuffix.contains(last.lowercased()) else { return nil }
            // A name keeps its "y".
            let word = phrase.split(separator: " ").last ?? ""
            if last == "y", word == word.lowercased(), let before = phrase.dropLast().last, !"aeiou".contains(before) {
                return phrase.dropLast() + Self.pluralSuffixForY
            }
            return phrase + Self.pluralSuffix
        }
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
