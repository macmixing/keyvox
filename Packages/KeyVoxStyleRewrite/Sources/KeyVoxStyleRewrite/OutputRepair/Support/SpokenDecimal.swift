import Foundation

/// A decimal said in words, with every word of its whole part.
struct SpokenDecimal {
    let tokens: Range<Int>
    let major: String
    let minor: String

    var text: String { "\(major).\(minor)" }

    static func all(in tokens: [RepairWordToken], text: String) -> [SpokenDecimal] {
        var decimals: [SpokenDecimal] = []
        for index in tokens.indices.dropFirst().dropLast()
        where index > decimals.last?.tokens.upperBound ?? 0 && RepairNumberParsing.isSpellOutDecimalSeparator(tokens[index]) {
            guard isJoined(index - 1, in: tokens, text: text), isJoined(index, in: tokens, text: text),
                  !NumberEvidenceRunAnalysis.isRepeatedCount(at: index - 1, in: tokens),
                  let major = major(before: index, notBefore: decimals.last?.tokens.upperBound ?? 0, in: tokens, text: text),
                  let minor = minor(after: index, in: tokens, text: text) else {
                continue
            }
            decimals.append(SpokenDecimal(tokens: major.start..<minor.end, major: major.digits, minor: minor.digits))
        }
        return decimals
    }

    private static func major(
        before separator: Int,
        notBefore limit: Int,
        in tokens: [RepairWordToken],
        text: String
    ) -> (start: Int, digits: String)? {
        var first = separator - 1
        while first > limit, isJoined(first - 1, in: tokens, text: text), isPart(tokens[first - 1]) { first -= 1 }

        for start in first..<separator {
            let hasArticle = start > limit && SpokenCardinal.isScale(tokens[start]) && tokens[start - 1].normalized == "a"
                && isJoined(start - 1, in: tokens, text: text)
            guard let digits = digits(of: tokens[start..<separator], impliesOne: hasArticle) else { continue }
            // What is left in front of it would be the rest of the same number.
            let previous = start > first ? tokens[start - 1] : nil
            guard previous.map({ SpokenCardinal.isScale($0) || SpokenCardinal.isConnector($0) }) != true else { return nil }
            return (hasArticle ? start - 1 : start, digits)
        }
        return nil
    }

    private static func isPart(_ token: RepairWordToken) -> Bool {
        RepairNumberParsing.numericValue(for: token) != nil || SpokenCardinal.isScale(token) || SpokenCardinal.isConnector(token)
    }

    private static func digits(of tokens: ArraySlice<RepairWordToken>, impliesOne: Bool) -> String? {
        if tokens.count == 1, let token = tokens.first, !SpokenCardinal.isScale(token) {
            return RepairNumberParsing.numericValue(for: token).map { token.text.allSatisfy(\.isNumber) ? token.text : String($0) }
        }
        return SpokenCardinal.value(ofWords: tokens.map(\.normalized), impliesOne: impliesOne).map(String.init)
    }

    /// Digits said one by one, or one number below a hundred.
    private static func minor(
        after separator: Int,
        in tokens: [RepairWordToken],
        text: String
    ) -> (end: Int, digits: String)? {
        var digits = ""
        var hasNumber = false
        var index = separator + 1
        while index < tokens.endIndex, isJoined(index - 1, in: tokens, text: text) {
            let value = RepairNumberParsing.numericValue(for: tokens[index])
            guard let value else {
                guard NumberEvidenceRunAnalysis.isDroppedZeroPlaceholderCandidate(tokens[index]) else { break }
                digits += "0"
                index += 1
                continue
            }
            if value >= RepairNumberParsing.apStyleNumeralLowerBound {
                guard digits.isEmpty, value < 100 else { break }
                let pair = index + 1 < tokens.endIndex && isJoined(index, in: tokens, text: text)
                    ? SpokenCardinal.value(ofWords: tokens[index...(index + 1)].map(\.normalized), impliesOne: false) : nil
                if let pair, pair < 100 { return (index + 2, String(pair)) }
                return (index + 1, tokens[index].text.allSatisfy(\.isNumber) ? tokens[index].text : String(value))
            }
            digits += tokens[index].text.allSatisfy(\.isNumber) ? tokens[index].text : String(value)
            hasNumber = true
            index += 1
        }
        return hasNumber ? (index, digits) : nil
    }

    private static func isJoined(_ index: Int, in tokens: [RepairWordToken], text: String) -> Bool {
        RepairNumberParsing.isNumberRunSeparator(between: tokens[index], and: tokens[index + 1], in: text)
    }
}
