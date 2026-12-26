import Foundation

public enum DictionaryTextNormalization {
    public static func normalizedPhrase(_ input: String) -> String {
        let folded = input
            .precomposedStringWithCompatibilityMapping
            .folding(options: [.diacriticInsensitive], locale: nil)

        let lower = folded.lowercased()
        let spaced = lower.replacingOccurrences(of: "[^a-z0-9']+", with: " ", options: .regularExpression)
        return spaced
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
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
}
