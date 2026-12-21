import Foundation

public enum DictionaryNumericTokens {
    private static let numericTokenRegex = try! NSRegularExpression(
        pattern: #"^(\d+)(?:st|nd|rd|th)?$"#,
        options: []
    )

    private static let cardinalSpellingsByNumericToken: [String: String] = {
        let formatter = makeSpellOutFormatter()
        var lookup: [String: String] = [:]
        for value in 0...999 {
            guard let spelledOut = spelledOutCardinal(for: value, using: formatter) else { continue }
            lookup[String(value)] = spelledOut
        }
        return lookup
    }()

    private static let cardinalNumericLookup: [String: String] = {
        cardinalSpellingsByNumericToken.reduce(into: [:]) { lookup, form in
            lookup[form.value] = form.key
        }
    }()

    private static let compactCardinalSpellingLookup: [String: String] = {
        cardinalSpellingsByNumericToken.values.reduce(into: [:]) { lookup, spelling in
            lookup[spelling.replacingOccurrences(of: " ", with: "")] = spelling
        }
    }()

    public static func isNumericToken(_ normalizedToken: String) -> Bool {
        let range = NSRange(location: 0, length: (normalizedToken as NSString).length)
        return numericTokenRegex.firstMatch(in: normalizedToken, options: [], range: range) != nil
    }

    public static func isOrdinalNumericToken(_ normalizedToken: String) -> Bool {
        isNumericToken(normalizedToken) && normalizedToken.last?.isLetter == true
    }

    public static func isNumberToken(_ normalizedToken: String) -> Bool {
        isNumericToken(normalizedToken)
            || cardinalNumericLookup[normalizedToken] != nil
            || compactCardinalSpellingLookup[normalizedToken] != nil
    }

    public static func tokenVariants(for normalizedToken: String) -> [String] {
        if let spelledOut = cardinalSpelling(for: normalizedToken) {
            return normalizedToken == spelledOut
                ? [normalizedToken]
                : [normalizedToken, spelledOut]
        }

        if let expandedSpelling = compactCardinalSpellingLookup[normalizedToken],
           expandedSpelling != normalizedToken {
            return [normalizedToken, expandedSpelling]
        }

        return [normalizedToken]
    }

    public static func cardinalSpelling(for normalizedToken: String) -> String? {
        guard let digits = numericToken(for: normalizedToken),
              let value = Int(digits) else {
            return nil
        }

        if let cachedSpelling = cardinalSpellingsByNumericToken[digits] {
            return cachedSpelling
        }

        return spelledOutCardinal(for: value, using: makeSpellOutFormatter())
    }

    private static func makeSpellOutFormatter() -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .spellOut
        return formatter
    }

    private static func spelledOutCardinal(for value: Int, using formatter: NumberFormatter) -> String? {
        guard let spelledOut = formatter.string(from: NSNumber(value: value)) else {
            return nil
        }
        return DictionaryTextNormalization.normalizedPhrase(spelledOut)
    }

    public static func numericToken(for normalizedToken: String) -> String? {
        let nsToken = normalizedToken as NSString
        let range = NSRange(location: 0, length: nsToken.length)
        guard let match = numericTokenRegex.firstMatch(in: normalizedToken, options: [], range: range) else {
            return nil
        }

        let digits = nsToken.substring(with: match.range(at: 1))
        return Int(digits).map(String.init) ?? digits
    }

    public static func numericValue(forCardinal phrase: String) -> String? {
        cardinalNumericLookup[phrase]
    }
}
