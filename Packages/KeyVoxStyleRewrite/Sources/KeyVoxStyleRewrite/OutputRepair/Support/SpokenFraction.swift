import Foundation

/// Parts of a whole, as words or as one character.
enum SpokenFraction {
    /// The characters that stand for a part, as a range of a regular expression.
    static let characterPattern = "[\\u00BC-\\u00BE\\u2150-\\u215E]"

    private static let values: [String: Decimal] = ["half": 0.5, "quarter": 0.25]

    /// Whether the word says which part of a whole the number before it counts, as in two thirds.
    static func isPart(_ token: RepairWordToken) -> Bool {
        let word = singular(token)
        // The ordinal of two is a unit of time and never a part.
        return values[word] != nil || word.allSatisfy(\.isLetter) && RepairNumberParsing.numericValue(for: token) == nil
            && (RepairNumberParsing.parsedOrdinalInteger(word) ?? 0) > 2
    }

    static func value(of token: RepairWordToken) -> Decimal? {
        values[singular(token)]
    }

    private static func singular(_ token: RepairWordToken) -> String {
        token.normalized.hasSuffix("s") ? String(token.normalized.dropLast()) : token.normalized
    }

    /// The value of digits that end with a character for a part, or nil without one.
    static func value(ofDigits digits: String) -> Decimal? {
        guard let last = digits.last, let part = value(of: last) else { return nil }
        let whole = digits.dropLast()
        return whole.isEmpty ? part : Decimal(string: String(whole)).map { $0 + part }
    }

    private static func value(of character: Character) -> Decimal? {
        guard character.wholeNumberValue == nil, String(character).range(of: characterPattern, options: .regularExpression) != nil,
              let value = character.unicodeScalars.first?.properties.numericValue else {
            return nil
        }
        return Decimal(value)
    }
}
