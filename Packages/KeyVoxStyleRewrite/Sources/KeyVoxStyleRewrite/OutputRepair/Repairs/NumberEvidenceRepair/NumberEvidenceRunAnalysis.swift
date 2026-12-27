import Foundation

enum NumberEvidenceRunAnalysis {
    static func sourceDecimalTexts(in text: String) -> [(text: String, major: String, minor: String)] {
        let tokens = RepairTokenization.wordTokens(in: text)
        guard tokens.count >= 3 else { return [] }

        var decimals: [(text: String, major: String, minor: String)] = []
        for index in tokens.indices {
            guard let decimalRun = decimalRunStarting(at: index, in: tokens, sourceText: text),
                  let evidence = NumberEvidence.components(in: Array(tokens[decimalRun])),
                  let decimalText = NumberEvidence.decimalReplacementText(
                    evidence: evidence,
                    tokens: Array(tokens[decimalRun])
                  ),
                  let separatorIndex = decimalText.firstIndex(of: ".") else {
                continue
            }

            decimals.append((
                text: decimalText,
                major: String(decimalText[..<separatorIndex]),
                minor: String(decimalText[decimalText.index(after: separatorIndex)...])
            ))
        }

        return decimals
    }

    static func decimalRunStarting(
        at index: Int,
        in tokens: [RepairWordToken],
        sourceText: String
    ) -> Range<Int>? {
        guard index + 2 < tokens.count,
              RepairNumberParsing.numericValue(for: tokens[index]) != nil,
              RepairNumberParsing.isSpellOutDecimalSeparator(tokens[index + 1]),
              RepairNumberParsing.isNumberRunSeparator(between: tokens[index], and: tokens[index + 1], in: sourceText),
              !isRepeatedCount(at: index, in: tokens) else {
            return nil
        }

        var endIndex = index + 2
        while endIndex < tokens.count,
              RepairNumberParsing.numericValue(for: tokens[endIndex]) != nil,
              RepairNumberParsing.isNumberRunSeparator(between: tokens[endIndex - 1], and: tokens[endIndex], in: sourceText) {
            endIndex += 1
        }

        return index..<endIndex
    }

    /// Whether a number and the word after it are said twice for emphasis. The first of the words is
    /// then what is counted, not the separator of a decimal.
    static func isRepeatedCount(at index: Int, in tokens: [RepairWordToken]) -> Bool {
        let maximumWordsBetween = 2
        guard index + 3 < tokens.count, tokens[index].normalized == tokens[index + 2].normalized else { return false }
        return tokens[(index + 3)...].prefix(maximumWordsBetween + 1).contains { $0.normalized == tokens[index + 1].normalized }
    }

    static func nextMatchedOriginalIndex(after index: Int, matches: [Int: Int]) -> Int? {
        matches.keys.filter { $0 > index }.min()
    }

    static func nextMatchedRewrittenIndex(after index: Int, matches: [Int: Int]) -> Int? {
        matches.values.filter { $0 > index }.min()
    }

    static func originalEvidenceRun(
        in tokens: [RepairWordToken],
        matching rewrittenEvidence: [NumberEvidence.Component],
        sourceText: String,
        rewrittenRun: [RepairWordToken],
        rewrittenText: String
    ) -> (tokens: [RepairWordToken], evidence: [NumberEvidence.Component])? {
        let candidates = contiguousNumberRuns(in: tokens, sourceText: sourceText)
        for candidate in candidates {
            guard let evidence = NumberEvidence.components(in: candidate),
                  NumberEvidence.isEquivalent(
                    evidence,
                    rewrittenEvidence,
                    leftRun: candidate,
                    rightRun: rewrittenRun,
                    leftText: sourceText,
                    rightText: rewrittenText
                  ) else {
                continue
            }
            return (candidate, evidence)
        }

        guard let evidence = NumberEvidence.components(in: tokens) else {
            return inferredDroppedZeroDigitSequence(in: tokens, matching: rewrittenEvidence, sourceText: sourceText)
        }
        return (tokens, evidence)
    }

    static func contiguousNumberRuns(in tokens: [RepairWordToken], sourceText: String) -> [[RepairWordToken]] {
        var runs: [[RepairWordToken]] = []
        var index = 0

        while index < tokens.count {
            guard RepairNumberParsing.numericValue(for: tokens[index]) != nil else {
                index += 1
                continue
            }

            var endIndex = index + 1
            while endIndex < tokens.count,
                  RepairNumberParsing.numericValue(for: tokens[endIndex]) != nil,
                  RepairNumberParsing.isNumberRunSeparator(between: tokens[endIndex - 1], and: tokens[endIndex], in: sourceText) {
                endIndex += 1
            }

            runs.append(Array(tokens[index..<endIndex]))
            index = endIndex
        }

        return runs
    }

    static func singleNumberEvidenceRun(
        in tokens: [RepairWordToken],
        sourceText: String,
        matching rewrittenEvidence: [NumberEvidence.Component]? = nil
    ) -> (tokens: [RepairWordToken], evidence: [NumberEvidence.Component])? {
        if let evidence = NumberEvidence.components(in: tokens) {
            return (tokens, evidence)
        }
        if let rewrittenEvidence,
           let inferred = inferredDroppedZeroDigitSequence(
            in: tokens,
            matching: rewrittenEvidence,
            sourceText: sourceText
           ) {
            return inferred
        }

        let runs = contiguousNumberRuns(in: tokens, sourceText: sourceText)
        guard runs.count == 1 else { return nil }
        let run = leadingSeparator(of: runs[0], in: tokens, sourceText: sourceText).map { [$0] + runs[0] } ?? runs[0]
        return NumberEvidence.components(in: run).map { (run, $0) }
    }

    /// The word for the decimal point in front of a number that was said without its zero.
    private static func leadingSeparator(
        of run: [RepairWordToken],
        in tokens: [RepairWordToken],
        sourceText: String
    ) -> RepairWordToken? {
        guard let previous = tokens.last(where: { $0.range.upperBound <= run[0].range.lowerBound }),
              RepairNumberParsing.isSpellOutDecimalSeparator(previous),
              RepairNumberParsing.isNumberRunSeparator(between: previous, and: run[0], in: sourceText) else {
            return nil
        }
        return previous
    }

    static func containsNumberEvidence(in tokens: [RepairWordToken], sourceText: String) -> Bool {
        NumberEvidence.components(in: tokens) != nil
            || contiguousNumberRuns(in: tokens, sourceText: sourceText).isEmpty == false
    }

    static func shouldPreserveOriginalSurface(tokens: [RepairWordToken], fullRun: [RepairWordToken], in text: String) -> Bool {
        if fullRun.count > tokens.count,
           fullRun.allSatisfy({ RepairNumberParsing.numericValue(for: $0) != nil }) {
            return true
        }

        return tokens.count == 1 && tokens.contains { token in
            isPunctuationTerminatedNumberCue(token: token, in: text)
        }
    }

    static func preservedSurfaceRange(
        leftAnchor: RepairWordToken,
        tokens: [RepairWordToken],
        fullRun: [RepairWordToken],
        rightAnchor: RepairWordToken
    ) -> Range<String.Index> {
        let start = leftAnchor.range.upperBound
        if fullRun.count > tokens.count,
           let nextRunToken = fullRun.first(where: { $0.range.lowerBound >= tokens[tokens.count - 1].range.upperBound }) {
            return start..<nextRunToken.range.lowerBound
        }
        return start..<rightAnchor.range.lowerBound
    }

    private static func isPunctuationTerminatedNumberCue(token: RepairWordToken, in text: String) -> Bool {
        guard !isOrderedListMarker(range: token.range, in: text),
              token.range.upperBound < text.endIndex else {
            return false
        }

        let next = text[token.range.upperBound]
        return next == "." || next == ","
    }

    static func isOrderedListMarker(range: Range<String.Index>, in text: String) -> Bool {
        guard isStartOfLine(range.lowerBound, in: text),
              range.upperBound < text.endIndex,
              text[range.upperBound] == "." || text[range.upperBound] == ")" else {
            return false
        }

        let afterMark = text.index(after: range.upperBound)
        return afterMark == text.endIndex || text[afterMark].isWhitespace
    }

    private static func isStartOfLine(_ index: String.Index, in text: String) -> Bool {
        guard index > text.startIndex else { return true }
        return text[text.index(before: index)].isNewline
    }

    private static func inferredDroppedZeroDigitSequence(
        in tokens: [RepairWordToken],
        matching rewrittenEvidence: [NumberEvidence.Component],
        sourceText: String
    ) -> (tokens: [RepairWordToken], evidence: [NumberEvidence.Component])? {
        guard tokens.count >= 3,
              let rewrittenValue = wholeNumberValue(from: rewrittenEvidence) else {
            return nil
        }

        var observedDigits = ""
        var inferredDigits = ""
        var parsedDigitCount = 0
        var inferredZeroCount = 0

        for index in tokens.indices {
            if index > tokens.startIndex,
               !RepairNumberParsing.isNumberRunSeparator(between: tokens[index - 1], and: tokens[index], in: sourceText) {
                return nil
            }

            if let value = RepairNumberParsing.numericValue(for: tokens[index]),
               (0...9).contains(value) {
                let digit = String(value)
                observedDigits += digit
                inferredDigits += digit
                parsedDigitCount += 1
            } else if isDroppedZeroPlaceholderCandidate(tokens[index]) {
                inferredDigits += "0"
                inferredZeroCount += 1
            } else {
                return nil
            }
        }

        let rewrittenDigits = String(rewrittenValue)
        guard parsedDigitCount >= 2,
              inferredZeroCount == 1,
              observedDigits == rewrittenDigits,
              inferredDigits.count > rewrittenDigits.count,
              let inferredValue = Int(inferredDigits),
              inferredValue != rewrittenValue else {
            return nil
        }

        return (tokens, [.value(inferredValue)])
    }

    private static func wholeNumberValue(from evidence: [NumberEvidence.Component]) -> Int? {
        guard evidence.count == 1,
              case let .value(value) = evidence[0] else {
            return nil
        }
        return value
    }

    static func isDroppedZeroPlaceholderCandidate(_ token: RepairWordToken) -> Bool {
        token.normalized == "oh" || token.normalized == "o"
    }
}
