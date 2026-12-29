import Foundation

enum RepairNumberParsing {
    static let apStyleNumeralLowerBound = 10

    private static let spokenPeriodName = "dot"

    private static let numberFormatterLocale = Locale(identifier: "en_US_POSIX")

    private static let spellOutNumberFormatter = numberFormatter(style: .spellOut)

    private static let ordinalNumberFormatter = numberFormatter(style: .ordinal)

    private static let spellOutIntegerTokens: Set<String> = [
        "zero", "oh", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
        "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen",
        "eighteen", "nineteen", "twenty", "thirty", "forty", "fifty", "sixty", "seventy",
        "eighty", "ninety", "hundred", "thousand", "million", "billion", "trillion",
        "quadrillion", "quintillion",
    ]

    private static let spellOutDecimalSeparatorToken: String? = {
        let unit = apStyleNumeralLowerBound / apStyleNumeralLowerBound
        let decimal = Double(unit) + (Double(unit) / Double(apStyleNumeralLowerBound))
        guard let spellOutDecimal = spellOutNumberFormatter.string(from: NSNumber(value: decimal)),
              let unitText = spellOutString(for: unit) else {
            return nil
        }

        return normalizedSpellOut(spellOutDecimal)
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
            .first { $0 != normalizedSpellOut(unitText) }
    }()

    private static func numberFormatter(style: NumberFormatter.Style) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = numberFormatterLocale
        formatter.numberStyle = style
        return formatter
    }

    static func spellOutString(for value: Int) -> String? {
        spellOutNumberFormatter.string(from: NSNumber(value: value))
    }

    static func parsedSpellOutInteger(_ text: String) -> Int? {
        let normalizedText = text.lowercased()
        if let value = SpelledNumberGrammar.integerValue(of: normalizedText) {
            return value
        }
        guard let candidate = SpelledNumberGrammar.readableForm(of: normalizedText),
              let number = spellOutNumberFormatter.number(from: candidate),
              let value = integerValue(from: number),
              spellOutMatches(candidate, value: value) else {
            return nil
        }
        return value
    }

    static func canStartSpellOutIntegerParsing(_ text: String) -> Bool {
        let normalizedTokens = normalizedSpellOut(text).split(whereSeparator: \.isWhitespace)
        guard !normalizedTokens.isEmpty else { return false }
        return normalizedTokens.allSatisfy { spellOutIntegerTokens.contains(String($0)) }
    }

    static func parsedSpellOutNumberPhrase(_ text: String) -> Int? {
        guard let candidate = SpelledNumberGrammar.readableForm(of: text.lowercased()),
              let number = spellOutNumberFormatter.number(from: candidate),
              let value = integerValue(from: number),
              spellOutNumberPhraseMatches(candidate, value: value) else {
            return nil
        }
        return value
    }

    static func parsedSpellOutNumberPhrase<Tokens: RandomAccessCollection>(_ tokens: Tokens) -> Int?
    where Tokens.Element == RepairWordToken, Tokens.Index == Int {
        guard !tokens.isEmpty,
              SpelledNumberGrammar.phraseEnd(startingAt: tokens.startIndex, in: tokens) == tokens.endIndex else {
            return nil
        }
        return parsedSpellOutPhrase(tokens)
    }

    static func parsedSpellOutNumberPhraseWithImpliedUnit(_ text: String) -> Int? {
        if let value = parsedSpellOutNumberPhrase(text) ?? parsedSpellOutInteger(text) {
            return value
        }
        guard let unitText = spellOutString(for: 1) else { return nil }
        let impliedUnitText = "\(unitText) \(text)"
        return parsedSpellOutNumberPhrase(impliedUnitText)
            ?? parsedSpellOutInteger(impliedUnitText)
    }

    /// The value of each number phrase in the tokens, in order, stopping once `limit` are found.
    static func spellOutNumberPhraseValues<Tokens: RandomAccessCollection>(
        in tokens: Tokens,
        limit: Int = .max
    ) -> [Int] where Tokens.Element == RepairWordToken, Tokens.Index == Int {
        var values: [Int] = []
        var index = tokens.startIndex
        while index < tokens.endIndex, values.count < limit {
            var endIndex = SpelledNumberGrammar.phraseEnd(startingAt: index, in: tokens)
            while endIndex > index {
                if let value = parsedSpellOutPhrase(tokens[index..<endIndex]) {
                    values.append(value)
                    break
                }
                endIndex -= 1
            }
            index = max(endIndex, index + 1)
        }
        return values
    }

    static func parsedOrdinalInteger(_ text: String) -> Int? {
        let normalizedText = text.lowercased()

        if let ordinalNumber = ordinalNumberFormatter.number(from: normalizedText),
           let ordinalValue = integerValue(from: ordinalNumber) {
            return ordinalValue
        }

        let candidates = [
            normalizedText,
            normalizedText.replacingOccurrences(of: #"\s+"#, with: "-", options: .regularExpression),
        ]

        for candidate in candidates {
            guard let number = spellOutNumberFormatter.number(from: candidate),
                  let value = integerValue(from: number) else {
                continue
            }
            return value
        }

        return nil
    }

    static func ordinalString(for value: Int) -> String? {
        ordinalNumberFormatter.string(from: NSNumber(value: value))
    }

    static func numericValue(for token: RepairWordToken) -> Int? {
        if token.text.allSatisfy(\.isNumber) {
            return Int(token.text)
        }
        return parsedSpellOutInteger(token.text)
    }

    static func parsedDigitSequence(from tokenTexts: some Sequence<String>) -> Int? {
        var digits = ""
        for text in tokenTexts {
            guard let value = parsedSpellOutInteger(text), (0...9).contains(value) else {
                return nil
            }
            digits += String(value)
        }
        return Int(digits)
    }

    static func parsedConnectorNumberRun(_ tokens: [RepairWordToken]) -> Int? {
        guard tokens.count >= 3,
              isSingleNumberToken(tokens[tokens.startIndex]),
              isSingleNumberToken(tokens[tokens.index(before: tokens.endIndex)]) else {
            return nil
        }

        let furthestConnectorIndex = min(
            SpelledNumberGrammar.phraseEnd(startingAt: tokens.startIndex, in: tokens),
            tokens.count - 2
        )
        for connectorIndex in tokens.indices.dropFirst().prefix(furthestConnectorIndex)
        where !isSingleNumberToken(tokens[connectorIndex]) && !isSpellOutDecimalSeparator(tokens[connectorIndex]) {
            let leftTokens = tokens[tokens.startIndex..<connectorIndex]
            let rightTokens = tokens[tokens.index(after: connectorIndex)..<tokens.endIndex]
            let hundredsBoundary = apStyleNumeralLowerBound * apStyleNumeralLowerBound
            guard let leftValue = parsedSpellOutNumberPhrase(leftTokens),
                  let rightValue = parsedSpellOutNumberPhrase(rightTokens),
                  leftValue >= hundredsBoundary,
                  leftValue.isMultiple(of: hundredsBoundary),
                  (1..<hundredsBoundary).contains(rightValue) else {
                continue
            }
            return leftValue + rightValue
        }

        return nil
    }

    static func isNumericToken(_ token: RepairTaggedToken) -> Bool {
        token.tag == .number
            || token.token.text.allSatisfy(\.isNumber)
            || SpelledNumberGrammar.isScale(token.token.normalized)
            || parsedSpellOutInteger(token.token.text) != nil
    }

    static func isSpellOutDecimalSeparator(_ token: RepairWordToken) -> Bool {
        isSpellOutDecimalSeparator(word: token.normalized)
    }

    static func isSpellOutDecimalSeparator(word: String) -> Bool {
        guard let spellOutDecimalSeparatorToken else {
            return false
        }

        return word == spellOutDecimalSeparatorToken || word == "\(spellOutDecimalSeparatorToken)s"
    }

    /// Whether the word is said between the parts of a version, where the name of the mark is as common as the
    /// word for a decimal.
    static func isSpokenVersionSeparator(_ token: RepairWordToken) -> Bool {
        isSpellOutDecimalSeparator(token) || token.normalized == spokenPeriodName
    }

    static func isNumberRunSeparator(between left: RepairWordToken, and right: RepairWordToken, in text: String) -> Bool {
        let separator = text[left.range.upperBound..<right.range.lowerBound]
        return separator.allSatisfy { $0.isWhitespace || $0 == "-" }
    }

    private static func integerValue(from number: NSNumber) -> Int? {
        // The largest whole number has no exact double, so a comparison with it would let one too many through.
        Int(exactly: number.doubleValue)
    }

    private static func spellOutMatches(_ text: String, value: Int) -> Bool {
        guard let spellOut = spellOutString(for: value) else {
            return false
        }

        return normalizedSpellOut(text) == normalizedSpellOut(spellOut)
    }

    private static func normalizedSpellOut(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private static func isSingleNumberToken(_ token: RepairWordToken) -> Bool {
        parsedSpellOutInteger(token.text) != nil
    }

    private static func parsedSpellOutPhrase(_ tokens: some Collection<RepairWordToken>) -> Int? {
        if tokens.count == 1, let token = tokens.first {
            return SpelledNumberGrammar.integerValue(of: token.text.lowercased())
        }
        return parsedSpellOutNumberPhrase(tokens.map(\.text).joined(separator: " "))
    }

    private static func spellOutNumberPhraseMatches(_ text: String, value: Int) -> Bool {
        guard let spellOut = spellOutString(for: value) else {
            return false
        }

        let sourceTokens = normalizedSpellOut(text).split(separator: " ").map(String.init)
        let canonicalTokens = normalizedSpellOut(spellOut).split(separator: " ").map(String.init)
        guard !sourceTokens.isEmpty, !canonicalTokens.isEmpty else {
            return false
        }

        var canonicalIndex = 0
        for sourceToken in sourceTokens {
            if canonicalIndex < canonicalTokens.count,
               sourceToken == canonicalTokens[canonicalIndex] {
                canonicalIndex += 1
            } else if parsedSpellOutInteger(sourceToken) != nil {
                return false
            }
        }

        return canonicalIndex == canonicalTokens.count
    }
}
