import Foundation

public enum DictionaryTextNormalization {
    /// Letters Unicode has no decomposition for, so removing accents leaves them as they are. The spellings are the
    /// ones used where the letter cannot be typed.
    private static let plainSpellings: [Character: String] = [
        "ß": "ss", "æ": "ae", "œ": "oe", "ø": "o", "ł": "l", "đ": "d", "ð": "d", "þ": "th", "ħ": "h", "ŧ": "t", "ı": "i",
    ]

    public static func isApostrophe(_ character: Character) -> Bool {
        switch character {
        case "'", "’", "ʼ", "ʻ": true
        default: false
        }
    }

    public static func normalizedPhrase(_ input: String) -> String {
        wordsSeparatedBySpaces(withPlainLetters(withoutAccents(input)))
    }

    /// `text` with plain spellings and straight apostrophes. Capitals stay.
    static func withPlainLetters(_ text: String) -> String {
        text.reduce(into: "") { spelled, character in
            if character.isASCII {
                spelled.append(character)
            } else if let plainSpelling = character.lowercased().first.flatMap({ plainSpellings[$0] }) {
                spelled += character.isUppercase ? plainSpelling.capitalized : plainSpelling
            } else {
                spelled.append(isApostrophe(character) ? "'" : character)
            }
        }
    }

    /// The key that decides whether two saved entries are the same one. It leaves out the plain spellings of letters
    /// and apostrophes, so entries that were saved side by side because they differ in one of those both stay.
    public static func duplicateEntryKey(_ input: String) -> String {
        wordsSeparatedBySpaces(withoutAccents(input))
    }

    public static func normalizedToken(_ input: String) -> String {
        guard !input.utf8.allSatisfy(isTokenByte) else { return input }
        let phrase = normalizedPhrase(input)
        return phrase.replacingOccurrences(of: " ", with: "")
    }

    /// Whether `byte` is one of the characters a normalized token is made of.
    static func isTokenByte(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "'"): true
        default: false
        }
    }

    private static func withoutAccents(_ input: String) -> String {
        input
            .precomposedStringWithCompatibilityMapping
            .folding(options: [.diacriticInsensitive], locale: nil)
            .lowercased()
    }

    private static func wordsSeparatedBySpaces(_ lowercased: String) -> String {
        lowercased
            .replacingOccurrences(of: "[^a-z0-9']+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }
}
