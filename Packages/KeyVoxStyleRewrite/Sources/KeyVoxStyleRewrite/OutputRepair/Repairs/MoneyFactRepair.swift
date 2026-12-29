import Foundation

struct MoneyFactRepair {
    private struct SourceMoneySpan {
        let majorValue: Int
        let minorValue: Int?
        let symbol: String
        let range: Range<String.Index>?
        let supportsSplitMajorRepair: Bool
        /// Whether the amount is an article and one word, as in a hundred.
        let isArticleAmount: Bool

        init(
            majorValue: Int,
            minorValue: Int?,
            symbol: String,
            range: Range<String.Index>? = nil,
            supportsSplitMajorRepair: Bool = false,
            isArticleAmount: Bool = false
        ) {
            self.majorValue = majorValue
            self.minorValue = minorValue
            self.symbol = symbol
            self.range = range
            self.supportsSplitMajorRepair = supportsSplitMajorRepair
            self.isArticleAmount = isArticleAmount
        }
    }

    private struct RewrittenMoneySpan {
        let majorValue: Int
        let minorValue: Int?
        let symbol: String
        let majorText: String
        let range: Range<String.Index>
    }

    func repair(original: String, rewritten: String) -> String {
        let rewritten = SplitPriceRepair().repair(original: original, rewritten: rewritten)
        let sourceSpans = sourceMoneySpans(in: original)
        guard !sourceSpans.isEmpty else {
            return MoneyDriftRepair().repair(original: original, rewritten: rewritten)
        }

        let splitMajorRepaired = repairSplitMajorMoneyAmount(sourceSpans: sourceSpans, rewritten: rewritten)
        let splitRepaired = repairSplitMoneyAmount(sourceSpans: sourceSpans, rewritten: splitMajorRepaired)
        let prefixedAmountDriftRepaired = repairPrefixedMoneyAmountDrift(
            sourceSpans: sourceSpans,
            rewritten: splitRepaired
        )
        let amountDriftRepaired = MoneyDriftRepair().repair(
            original: original,
            rewritten: prefixedAmountDriftRepaired
        )
        let redundantMinorUnitRepaired = repairRedundantMinorUnit(
            sourceSpans: sourceSpans,
            rewritten: amountDriftRepaired
        )
        return repairUnformattedMoneyAmount(
            sourceSpans: sourceSpans,
            rewritten: redundantMinorUnitRepaired
        )
    }

    private func repairSplitMajorMoneyAmount(sourceSpans: [SourceMoneySpan], rewritten: String) -> String {
        guard sourceSpans.count == 1,
              let sourceSpan = sourceSpans.first,
              sourceSpan.minorValue == nil,
              sourceSpan.supportsSplitMajorRepair else {
            return rewritten
        }

        let rewrittenSpans = rewrittenMoneySpans(in: rewritten)
        guard rewrittenSpans.count == 2,
              rewrittenSpans.allSatisfy({ $0.symbol == sourceSpan.symbol }) else {
            return rewritten
        }

        let firstSpan = rewrittenSpans[0]
        let secondSpan = rewrittenSpans[1]
        let bridgeTokens = RepairTokenization.taggedTokens(in: rewritten).filter { token in
            token.token.range.lowerBound >= firstSpan.range.upperBound
                && token.token.range.upperBound <= secondSpan.range.lowerBound
        }
        guard bridgeTokens.count <= 3,
              bridgeTokens.contains(where: { $0.tag == .conjunction }) else {
            return rewritten
        }

        var repaired = rewritten
        repaired.replaceSubrange(
            firstSpan.range.lowerBound..<secondSpan.range.upperBound,
            with: formattedGroupedMoneyAmount(symbol: sourceSpan.symbol, sourceSpan: sourceSpan)
        )
        return repaired
    }

    private func repairSplitMoneyAmount(sourceSpans: [SourceMoneySpan], rewritten: String) -> String {
        RepairMatching.replacingMatches(
            in: rewritten,
            pattern: "(\(CurrencyUnits.symbolPattern))\\s*(\\d+)\\s+and(?:\\s+[\\p{L}'’]+){0,2}\\s+(\(CurrencyUnits.symbolPattern))\\s*(\\d{1,2})(?!\\d|\\.\\d)",
            options: []
        ) { match, nsText in
            guard match.numberOfRanges == 5,
                  let major = Int(nsText.substring(with: match.range(at: 2))),
                  let minor = Int(nsText.substring(with: match.range(at: 4))),
                  minor < 100,
                  let sourceSpan = sourceSpans.first(where: { sourceSpan in
                    sourceSpan.majorValue == major && sourceSpan.minorValue != nil
                  }) else {
                return nil
            }

            let symbol = nsText.substring(with: match.range(at: 1))
            guard symbol == nsText.substring(with: match.range(at: 3)),
                  symbol == sourceSpan.symbol else {
                return nil
            }
            return formattedMoneyAmount(symbol: symbol, sourceSpan: sourceSpan, matchingMajorText: nsText.substring(with: match.range(at: 2)))
        }
    }

    private func repairPrefixedMoneyAmountDrift(sourceSpans: [SourceMoneySpan], rewritten: String) -> String {
        guard sourceSpans.count == 1,
              let sourceSpan = sourceSpans.first,
              sourceSpan.minorValue == nil else {
            return rewritten
        }

        let rewrittenSpans = rewrittenMoneySpans(in: rewritten)
        guard rewrittenSpans.count == 1,
              let rewrittenSpan = rewrittenSpans.first,
              rewrittenSpan.symbol == sourceSpan.symbol,
              let prefixedRange = prefixedMixedMoneyRange(
                  sourceSpan: sourceSpan,
                  rewrittenSpan: rewrittenSpan,
                  in: rewritten
              ) else {
            return rewritten
        }

        var repaired = rewritten
        repaired.replaceSubrange(
            prefixedRange,
            with: formattedGroupedMoneyAmount(symbol: sourceSpan.symbol, sourceSpan: sourceSpan)
        )
        return repaired
    }

    private func prefixedMixedMoneyRange(
        sourceSpan: SourceMoneySpan,
        rewrittenSpan: RewrittenMoneySpan,
        in rewritten: String
    ) -> Range<String.Index>? {
        let taggedTokens = RepairTokenization.taggedTokens(in: rewritten)
        let precedingTokens = taggedTokens.filter {
            $0.token.range.upperBound <= rewrittenSpan.range.lowerBound
        }
        guard let connector = precedingTokens.last,
              connector.tag == .conjunction,
              rewritten[connector.token.range.upperBound..<rewrittenSpan.range.lowerBound].allSatisfy(\.isWhitespace) else {
            return nil
        }

        var prefixTokens = [connector]
        var nextLowerBound = connector.token.range.lowerBound
        for token in precedingTokens.dropLast().reversed() {
            let separator = rewritten[token.token.range.upperBound..<nextLowerBound]
            guard separator.allSatisfy(\.isWhitespace) else { break }

            let isNumeric = RepairNumberParsing.numericValue(for: token.token) != nil
                || RepairNumberParsing.parsedSpellOutNumberPhraseWithImpliedUnit(token.token.text) != nil
            if isNumeric || token.tag == .determiner {
                prefixTokens.insert(token, at: prefixTokens.startIndex)
                nextLowerBound = token.token.range.lowerBound
                if token.tag == .determiner {
                    break
                }
            } else {
                break
            }
        }

        let numericPrefixTokens = prefixTokens
            .filter { $0.tag != .determiner }
            .map(\.token)
        let rewrittenMoneyTokens = RepairTokenization.wordTokens(
            in: String(rewritten[rewrittenSpan.range])
        )
        guard numericPrefixTokens.count >= 2,
              mixedGroupedMagnitudeValue(in: numericPrefixTokens + rewrittenMoneyTokens) == sourceSpan.majorValue,
              let firstPrefixToken = prefixTokens.first else {
            return nil
        }

        return firstPrefixToken.token.range.lowerBound..<rewrittenSpan.range.upperBound
    }

    private func repairRedundantMinorUnit(sourceSpans: [SourceMoneySpan], rewritten: String) -> String {
        let sourceSpansWithMinor = sourceSpans.filter { $0.minorValue != nil }
        guard !sourceSpansWithMinor.isEmpty else { return rewritten }

        return RepairMatching.replacingMatches(
            in: rewritten,
            pattern: "(\(CurrencyUnits.symbolPattern))\\s*(\\d+)\\.(\\d{1,2})\\s+(\(CurrencyUnits.unitPattern(for: .minor)))(?![\\p{L}'’])",
            options: [.caseInsensitive]
        ) { match, nsText in
            guard match.numberOfRanges == 5,
                  let major = Int(nsText.substring(with: match.range(at: 2))),
                  let minor = Int(nsText.substring(with: match.range(at: 3)).padding(toLength: 2, withPad: "0", startingAt: 0)) else {
                return nil
            }

            let symbol = nsText.substring(with: match.range(at: 1))
            let minorUnit = CurrencyUnits.unit(for: nsText.substring(with: match.range(at: 4)))
            guard minorUnit?.symbol == symbol,
                  minorUnit?.scale == .minor,
                  let sourceSpan = sourceSpansWithMinor.first(where: {
                    $0.symbol == symbol
                        && $0.majorValue == major
                        && $0.minorValue == minor
                  }) else {
                return nil
            }

            return formattedMoneyAmount(symbol: symbol, sourceSpan: sourceSpan, matchingMajorText: nsText.substring(with: match.range(at: 2)))
        }
    }

    private func formattedMoneyAmount(
        symbol: String,
        sourceSpan: SourceMoneySpan,
        matchingMajorText: String
    ) -> String {
        // Only amounts of a thousand and more are grouped, so a smaller one takes no comma from the wrong price.
        let majorText = majorValueText(sourceSpan.majorValue, matching: sourceSpan.majorValue < 1_000 ? "" : matchingMajorText)
        if let minorValue = sourceSpan.minorValue {
            return "\(symbol)\(majorText).\(String(format: "%02d", minorValue))"
        }
        return "\(symbol)\(majorText)"
    }

    private func formattedGroupedMoneyAmount(symbol: String, sourceSpan: SourceMoneySpan) -> String {
        let majorText = MoneyFormatting.grouped(sourceSpan.majorValue)
        if let minorValue = sourceSpan.minorValue {
            return "\(symbol)\(majorText).\(String(format: "%02d", minorValue))"
        }
        return "\(symbol)\(majorText)"
    }

    private func majorValueText(_ value: Int, matching rewrittenMajorText: String) -> String {
        rewrittenMajorText.contains(",") ? MoneyFormatting.grouped(value) : "\(value)"
    }

    private func integerAmount(from text: String) -> Int? {
        Int(text.replacingOccurrences(of: ",", with: ""))
    }

    private func moneyValues(in tokens: [RepairWordToken], impliesOne: Bool) -> (majorValue: Int, minorValue: Int?)? {
        if let mixedGroupedMagnitudeValue = mixedGroupedMagnitudeValue(in: tokens) {
            return (mixedGroupedMagnitudeValue, nil)
        }

        if let decimalValues = decimalMoneyValues(in: tokens) {
            return decimalValues
        }

        if let evidence = NumberEvidence.components(in: tokens),
           let decimalText = NumberEvidence.decimalReplacementText(evidence: evidence, tokens: tokens),
           let separatorIndex = decimalText.firstIndex(of: ".") {
            let majorText = String(decimalText[..<separatorIndex])
            let minorText = String(decimalText[decimalText.index(after: separatorIndex)...])
            if !minorText.isEmpty,
               minorText.count <= 2,
               let majorValue = Int(majorText),
               let minorValue = Int(minorText.padding(toLength: 2, withPad: "0", startingAt: 0)) {
                return (majorValue, minorValue)
            }
        }

        guard let majorValue = NumberEvidence.parsedValue(in: tokens, impliesOne: impliesOne) else {
            return nil
        }
        return (majorValue, nil)
    }

    private func mixedGroupedMagnitudeValue(in tokens: [RepairWordToken]) -> Int? {
        func isConnector(_ token: RepairWordToken) -> Bool {
            RepairNumberParsing.numericValue(for: token) == nil
                && RepairNumberParsing.parsedSpellOutNumberPhraseWithImpliedUnit(token.text) == nil
                && !RepairNumberParsing.isSpellOutDecimalSeparator(token)
        }
        guard let connectorIndex = tokens.firstIndex(where: isConnector),
              connectorIndex > tokens.startIndex,
              connectorIndex < tokens.index(before: tokens.endIndex),
              !tokens[(connectorIndex + 1)...].contains(where: isConnector) else {
            return nil
        }

        let leftTokens = Array(tokens[..<connectorIndex])
        let rightTokens = Array(tokens[(connectorIndex + 1)...])
        let leftText = leftTokens.map(\.text).joined(separator: " ")
        guard let leftValue = NumberEvidence.parsedValue(in: leftTokens)
                ?? RepairNumberParsing.parsedSpellOutNumberPhraseWithImpliedUnit(leftText),
              (100..<1_000).contains(leftValue),
              leftValue.isMultiple(of: 100),
              rightTokens.count >= 2,
              rightTokens[0].text.allSatisfy(\.isNumber),
              rightTokens.dropFirst().allSatisfy({ token in
                  token.text.count == 3 && token.text.allSatisfy(\.isNumber)
              }),
              let rightValue = Int(rightTokens.map(\.text).joined()) else {
            return nil
        }

        var scale = 1
        for _ in rightTokens.dropFirst() {
            let multiplied = scale.multipliedReportingOverflow(by: 1_000)
            guard !multiplied.overflow else { return nil }
            scale = multiplied.partialValue
        }
        let upperBound = scale.multipliedReportingOverflow(by: 1_000)
        guard !upperBound.overflow,
              leftValue < scale,
              rightValue >= scale,
              rightValue < upperBound.partialValue else {
            return nil
        }

        let scaledLeft = leftValue.multipliedReportingOverflow(by: scale)
        guard !scaledLeft.overflow else { return nil }
        let combined = scaledLeft.partialValue.addingReportingOverflow(rightValue)
        return combined.overflow ? nil : combined.partialValue
    }

    private func repairUnformattedMoneyAmount(sourceSpans: [SourceMoneySpan], rewritten: String) -> String {
        guard WrittenPrice.all(in: rewritten).isEmpty else { return rewritten }

        let rewrittenSourceSpans = sourceMoneySpans(in: rewritten).map { span in
            // Without its range an amount stays as the model wrote it.
            isCertainlyMoney(span, in: rewritten) && !sharesUnit(span, in: rewritten)
                ? span
                : SourceMoneySpan(majorValue: span.majorValue, minorValue: span.minorValue, symbol: span.symbol)
        }
        guard rewrittenSourceSpans.count == sourceSpans.count,
              zip(sourceSpans, rewrittenSourceSpans).allSatisfy({ sourceSpan, rewrittenSpan in
                  sourceSpan.symbol == rewrittenSpan.symbol
                      && sourceSpan.majorValue == rewrittenSpan.majorValue
                      && sourceSpan.minorValue == rewrittenSpan.minorValue
              }) else {
            return rewritten
        }

        var repaired = rewritten
        for (sourceSpan, rewrittenSpan) in zip(sourceSpans, rewrittenSourceSpans).reversed() {
            // Fixed phrases often start with an article, so those amounts stay as the model wrote them.
            guard let range = rewrittenSpan.range, !rewrittenSpan.isArticleAmount else { continue }
            repaired.replaceSubrange(
                range,
                with: formattedGroupedMoneyAmount(symbol: sourceSpan.symbol, sourceSpan: sourceSpan)
            )
        }
        return repaired
    }

    /// Whether an amount can only be money. Without a minor unit, pounds are as likely a weight.
    private func isCertainlyMoney(_ span: SourceMoneySpan, in text: String) -> Bool {
        guard let range = span.range,
              let unit = RepairTokenization.wordTokens(in: String(text[range])).last,
              CurrencyUnits.hasOtherMeaning(unit.normalized) else {
            return true
        }
        return span.minorValue != nil
    }

    /// Whether the unit also belongs to a number joined on before, which a symbol would take it from.
    private func sharesUnit(_ span: SourceMoneySpan, in text: String) -> Bool {
        guard let start = span.range?.lowerBound else { return false }
        let tokens = RepairTokenization.wordTokens(in: text)
        guard let index = tokens.firstIndex(where: { $0.range.lowerBound == start }), index > 1,
              NumeralContext.isJoiningWord(tokens[index - 1]) else {
            return false
        }
        return tokens[index - 2].text.allSatisfy(\.isNumber) || RepairNumberParsing.canStartSpellOutIntegerParsing(tokens[index - 2].text)
    }

    private func decimalMoneyValues(in tokens: [RepairWordToken]) -> (majorValue: Int, minorValue: Int?)? {
        guard let separatorIndex = tokens.firstIndex(where: RepairNumberParsing.isSpellOutDecimalSeparator),
              separatorIndex > tokens.startIndex,
              separatorIndex < tokens.index(before: tokens.endIndex),
              tokens[(separatorIndex + 1)...].contains(where: RepairNumberParsing.isSpellOutDecimalSeparator) == false,
              let majorValue = NumberEvidence.parsedValue(in: Array(tokens[..<separatorIndex])) else {
            return nil
        }

        var minorParts: [String] = []
        for token in tokens[(separatorIndex + 1)...] {
            guard let value = RepairNumberParsing.numericValue(for: token),
                  (0..<100).contains(value) else {
                return nil
            }
            if token.text.allSatisfy(\.isNumber) {
                minorParts.append(token.text)
            } else {
                minorParts.append(String(value))
            }
        }

        let minorText = minorParts.joined()
        guard !minorText.isEmpty,
              minorText.count <= 2,
              let minorValue = Int(minorText.padding(toLength: 2, withPad: "0", startingAt: 0)) else {
            return nil
        }
        return (majorValue, minorValue)
    }

    private func rewrittenMoneySpans(in text: String) -> [RewrittenMoneySpan] {
        // The figure before a scale word is only part of a price. Counting the others alone would pair them with
        // the wrong dictated prices.
        if CurrencyUnits.hasScaledPrice(text) { return [] }
        let pattern = "(\(CurrencyUnits.symbolPattern))\\s*(\\d{1,3}(?:,\\d{3})+|\\d+)(?:\\.(\\d{1,2}))?(?!\\d|\\.\\d)"
        let nsText = text as NSString
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)).compactMap { match in
            guard match.numberOfRanges == 4,
                  let fullRange = Range(match.range(at: 0), in: text),
                  let majorValue = integerAmount(from: nsText.substring(with: match.range(at: 2))) else {
                return nil
            }

            let minorRange = match.range(at: 3)
            let minorValue = minorRange.location == NSNotFound
                ? nil
                : Int(nsText.substring(with: minorRange).padding(toLength: 2, withPad: "0", startingAt: 0))
            return RewrittenMoneySpan(
                majorValue: majorValue,
                minorValue: minorValue,
                symbol: nsText.substring(with: match.range(at: 1)),
                majorText: nsText.substring(with: match.range(at: 2)),
                range: fullRange
            )
        }
    }

    private func sourceMoneySpans(in text: String) -> [SourceMoneySpan] {
        let taggedTokens = RepairTokenization.taggedTokens(in: text)
        guard let lastUnitIndex = taggedTokens.lastIndex(where: { CurrencyUnits.unit(for: $0) != nil }) else {
            return []
        }

        // Every span ends at a currency unit, so nothing after the last one can belong to a span.
        let tokens = Array(taggedTokens.prefix(lastUnitIndex + 2))

        var spans: [SourceMoneySpan] = []
        var index = tokens.startIndex
        while index < tokens.endIndex {
            let impliesOne = followsArticle(index, in: tokens)
            guard let majorRun = numericRunBeforeUnit(startingAt: index, in: tokens, sourceText: text),
                  majorRun.endIndex < tokens.endIndex,
                  let moneyValues = moneyValues(
                      in: Array(tokens[majorRun.range].map(\.token)),
                      impliesOne: impliesOne
                  ),
                  let majorUnit = CurrencyUnits.unit(for: tokens[majorRun.endIndex]),
                  majorUnit.scale == .major,
                  !(majorRun.endIndex + 1 < tokens.endIndex && CurrencyUnits.unit(for: tokens[majorRun.endIndex + 1])?.scale == .minor) else {
                // Repairing without an amount that could not be read would replace a price that may be right.
                if CurrencyUnits.unit(for: tokens[index])?.scale == .major,
                   continuesNumber(at: index, in: tokens, sourceText: text) {
                    return []
                }
                index += 1
                continue
            }
            guard !continuesNumber(at: index, in: tokens, sourceText: text) else { return [] }

            var minorValue = moneyValues.minorValue
            var nextIndex = majorRun.endIndex + 1
            if minorValue == nil,
               nextIndex < tokens.endIndex,
               tokens[nextIndex].tag == .conjunction,
               let minorStartIndex = minorStartIndex(afterConjunctionAt: nextIndex, in: tokens),
               let minorRun = numericRunBeforeUnit(startingAt: minorStartIndex, in: tokens, sourceText: text),
               minorRun.endIndex < tokens.endIndex,
               let parsedMinorValue = NumberEvidence.parsedValue(in: Array(tokens[minorRun.range].map(\.token))),
               parsedMinorValue < 100,
               let minorUnit = CurrencyUnits.unit(for: tokens[minorRun.endIndex]),
               minorUnit.scale == .minor {
                minorValue = parsedMinorValue
                nextIndex = minorRun.endIndex + 1
            } else if minorValue == nil, let cents = SpokenCents.following(majorRun.endIndex, in: taggedTokens, text: text) {
                minorValue = cents.value
                nextIndex = cents.end
            }

            let spanStartIndex: Int
            if majorRun.range.lowerBound > tokens.startIndex,
               tokens[majorRun.range.lowerBound - 1].tag == .determiner,
               RepairNumberParsing.numericValue(for: tokens[majorRun.range.lowerBound].token) == nil,
               RepairNumberParsing.parsedSpellOutNumberPhraseWithImpliedUnit(
                   tokens[majorRun.range.lowerBound].token.text
               ) != nil,
               !describesNextWord(unitAt: nextIndex - 1, in: taggedTokens, sourceText: text) {
                spanStartIndex = majorRun.range.lowerBound - 1
            } else {
                spanStartIndex = majorRun.range.lowerBound
            }
            let isMixedAmount = mixedGroupedMagnitudeValue(in: Array(tokens[majorRun.range].map(\.token))) != nil
            spans.append(SourceMoneySpan(
                majorValue: moneyValues.majorValue,
                minorValue: minorValue,
                symbol: majorUnit.symbol,
                range: tokens[spanStartIndex].token.range.lowerBound..<taggedTokens[nextIndex - 1].token.range.upperBound,
                supportsSplitMajorRepair: isMixedAmount,
                isArticleAmount: impliesOne && majorRun.range.count == 1
            ))
            index = nextIndex
        }

        return spans
    }

    private func minorStartIndex(afterConjunctionAt conjunctionIndex: Int, in tokens: [RepairTaggedToken]) -> Int? {
        let maximumSkippedTokens = 2
        var index = conjunctionIndex + 1
        var skippedTokens = 0

        while index < tokens.endIndex {
            if RepairNumberParsing.isNumericToken(tokens[index]) {
                return index
            }
            if CurrencyUnits.unit(for: tokens[index]) != nil {
                return nil
            }
            guard skippedTokens < maximumSkippedTokens else {
                return nil
            }
            skippedTokens += 1
            index += 1
        }

        return nil
    }

    private func numericRun(
        startingAt index: Int,
        in tokens: [RepairTaggedToken],
        sourceText: String
    ) -> (range: Range<Int>, endIndex: Int)? {
        guard index < tokens.endIndex, RepairNumberParsing.isNumericToken(tokens[index]) else { return nil }

        var endIndex = index + 1
        while endIndex < tokens.endIndex,
              isMoneyNumberRunSeparator(
                between: tokens[endIndex - 1].token,
                and: tokens[endIndex].token,
                in: sourceText
              ) {
            guard RepairNumberParsing.isNumericToken(tokens[endIndex])
                    || RepairNumberParsing.isSpellOutDecimalSeparator(tokens[endIndex].token)
                    || joinsNumberParts(endIndex, in: tokens)
                    || RepairNumberParsing.canStartSpellOutIntegerParsing(tokens[endIndex].token.text)
                    && numberPhraseCanContinue(
                        range: index...endIndex,
                        in: tokens
                    ) else {
                break
            }
            endIndex += 1
        }
        return (index..<endIndex, endIndex)
    }

    private func numericRunBeforeUnit(
        startingAt index: Int,
        in tokens: [RepairTaggedToken],
        sourceText: String
    ) -> (range: Range<Int>, endIndex: Int)? {
        guard index < tokens.endIndex, RepairNumberParsing.isNumericToken(tokens[index]),
              !isDecimalPart(index, in: tokens, sourceText: sourceText),
              !continuesScale(index, in: tokens, sourceText: sourceText) else {
            return nil
        }

        var bestRun: (range: Range<Int>, endIndex: Int)?
        var endIndex = index + 1
        while endIndex < tokens.endIndex {
            if CurrencyUnits.unit(for: tokens[endIndex]) != nil,
               moneyValues(
                   in: Array(tokens[index..<endIndex].map(\.token)),
                   impliesOne: followsArticle(index, in: tokens)
               ) != nil {
                bestRun = (index..<endIndex, endIndex)
            }

            guard endIndex < tokens.endIndex,
                  isMoneyNumberRunSeparator(
                    between: tokens[endIndex - 1].token,
                    and: tokens[endIndex].token,
                    in: sourceText
                  ),
                  RepairNumberParsing.isNumericToken(tokens[endIndex])
                    || RepairNumberParsing.isSpellOutDecimalSeparator(tokens[endIndex].token)
                    || joinsNumberParts(endIndex, in: tokens)
                    || RepairNumberParsing.canStartSpellOutIntegerParsing(tokens[endIndex].token.text)
                    && numberPhraseCanContinue(
                        range: index...endIndex,
                        in: tokens
                    ) else {
                break
            }
            endIndex += 1
        }

        return bestRun ?? numericRun(startingAt: index, in: tokens, sourceText: sourceText)
    }

    /// Whether the digits come after a decimal point. They are not an amount without what is before it.
    private func isDecimalPart(_ index: Int, in tokens: [RepairTaggedToken], sourceText: String) -> Bool {
        guard index > tokens.startIndex else { return false }
        let (whole, part) = (tokens[index - 1].token, tokens[index].token)
        return sourceText[whole.range.upperBound..<part.range.lowerBound] == "." && (whole.text + part.text).allSatisfy(\.isNumber)
    }

    /// Whether a scale word right before belongs to the same number, so the amount does not start here.
    private func continuesScale(_ index: Int, in tokens: [RepairTaggedToken], sourceText: String) -> Bool {
        guard index > tokens.startIndex else { return false }
        let scaleIndex = joinsNumberParts(index - 1, in: tokens) ? index - 2 : index - 1
        return NumeralContext.isBareScale(tokens[scaleIndex].token)
            && RepairNumberParsing.isNumberRunSeparator(between: tokens[index - 1].token, and: tokens[index].token, in: sourceText)
    }

    /// Whether a conjunction stands inside one number. That only happens after full hundreds, otherwise it joins
    /// two numbers.
    private func joinsNumberParts(_ index: Int, in tokens: [RepairTaggedToken]) -> Bool {
        guard index > tokens.startIndex, tokens[index].tag == .conjunction else { return false }
        let previous = tokens[index - 1].token
        return NumeralContext.isBareScale(previous) || previous.text.allSatisfy(\.isNumber) && previous.text.hasSuffix("00")
    }

    private func numberPhraseCanContinue(range: ClosedRange<Int>, in tokens: [RepairTaggedToken]) -> Bool {
        // The last token is not a number by itself, so only a phrase or a pair of phrases can give the run a value.
        let run = tokens[range].lazy.map(\.token)
        return RepairNumberParsing.parsedSpellOutNumberPhrase(run) != nil
            || RepairNumberParsing.spellOutNumberPhraseValues(in: run, limit: 2).count == 2
    }

    /// Whether the price describes a thing, as in a bill of that amount, so its article belongs to the thing.
    private func describesNextWord(unitAt index: Int, in tokens: [RepairTaggedToken], sourceText: String) -> Bool {
        let unit = tokens[index].token
        guard index + 1 < tokens.endIndex, CurrencyUnits.isSingular(unit.normalized) else { return false }
        return sourceText[unit.range.upperBound..<tokens[index + 1].token.range.lowerBound].allSatisfy(\.isWhitespace)
    }

    private func followsArticle(_ index: Int, in tokens: [RepairTaggedToken]) -> Bool {
        guard index > tokens.startIndex, tokens[index - 1].token.normalized == "a" else { return false }
        // After these words the article is part of a fraction, not a whole hundred or million.
        return index < 2 || !["half", "of"].contains(tokens[index - 2].token.normalized)
    }

    /// Whether the words right before a number belong to the same spoken number.
    private func continuesNumber(at index: Int, in tokens: [RepairTaggedToken], sourceText: String) -> Bool {
        func joined(_ left: Int) -> RepairWordToken? {
            guard left >= tokens.startIndex else { return nil }
            let (token, next) = (tokens[left].token, tokens[left + 1].token)
            let separator = sourceText[token.range.upperBound..<next.range.lowerBound]
            let isPause = SpokenCardinal.isScale(token)
                && separator.trimmingCharacters(in: .whitespaces) == ","
                && RepairNumberParsing.canStartSpellOutIntegerParsing(next.text)
            return separator == "." || isPause || isMoneyNumberRunSeparator(between: token, and: next, in: sourceText)
                ? token
                : nil
        }

        guard let previous = joined(index - 1) else { return false }
        if SpokenCardinal.isConnector(previous) {
            return joined(index - 2).map(SpokenCardinal.isScale) == true
        }
        return previous.text.allSatisfy(\.isNumber)
            || RepairNumberParsing.canStartSpellOutIntegerParsing(previous.text)
            || RepairNumberParsing.isSpellOutDecimalSeparator(previous)
    }

    private func isMoneyNumberRunSeparator(
        between left: RepairWordToken,
        and right: RepairWordToken,
        in text: String
    ) -> Bool {
        if RepairNumberParsing.isNumberRunSeparator(between: left, and: right, in: text) {
            return true
        }

        let separator = text[left.range.upperBound..<right.range.lowerBound]
        return separator == ","
            && left.text.allSatisfy(\.isNumber)
            && right.text.allSatisfy(\.isNumber)
            && right.text.count == 3
    }
}
