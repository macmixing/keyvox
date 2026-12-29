import Foundation
import KeyVoxLinguistics

/// Marks the numbers the model was right to write differently, by putting its form into the dictated text the
/// number repairs compare with. Covers dates said as ordinals and numbers the speaker corrected.
struct DictatedNumberAgreement {
    private struct DictatedNumber {
        let tokens: Range<Int>
        let value: Int
    }

    /// Words that keep the first number and turn the second one down.
    private static let negations: Set<String> = ["not", "never"]

    func settled(original: String, rewritten: String) -> String {
        var original = original
        var tokens = RepairTokenization.wordTokens(in: original)
        if SpokenClockTime.mayOccur(in: tokens) {
            original = settlingClockTimes(original: original, tokens: tokens, rewritten: rewritten)
            tokens = RepairTokenization.wordTokens(in: original)
        }
        // Reading a number is slow, so most dictations are ruled out by their words alone.
        guard tokens.contains(where: { CalendarNames.months.contains($0.normalized) })
                || tokens.lazy.filter(mayBeNumber).prefix(2).count == 2 else {
            return original
        }
        let rewrittenTokens = RepairTokenization.wordTokens(in: rewritten)
        for settling in [settlingWrittenDates, settlingSharedScales, settlingCorrections] {
            let settled = settling(original, tokens, rewritten, rewrittenTokens)
            guard settled != original else { continue }
            original = settled
            tokens = RepairTokenization.wordTokens(in: original)
        }
        return original
    }

    private func mayBeNumber(_ token: RepairWordToken) -> Bool {
        token.text.allSatisfy(\.isNumber) || RepairNumberParsing.canStartSpellOutIntegerParsing(token.text)
    }

    // MARK: Clock times

    private func settlingClockTimes(original: String, tokens: [RepairWordToken], rewritten: String) -> String {
        let written = Set(clockTimes(in: rewritten))
        // A time that was dictated in figures stands for itself, so only the others can stand for spoken ones.
        let unexplained = written.subtracting(clockTimes(in: original))
        guard !unexplained.isEmpty else { return original }

        let normalizedRewrite = rewritten.lowercased()
        let edits = SpokenClockTime.all(in: tokens).compactMap { time -> NumberEvidenceRepairSupport.Edit? in
            guard unexplained.contains(time.text)
                    || time.isCertain && !normalizedRewrite.contains(original[time.range].lowercased()) else {
                return nil
            }
            return (time.range, time.text)
        }
        return NumberEvidenceRepairSupport.applying(edits, to: original)
    }

    private func clockTimes(in text: String) -> [String] {
        let tokens = RepairTokenization.wordTokens(in: text)
        return zip(tokens, tokens.dropFirst()).compactMap { hour, minutes in
            guard minutes.text.count == 2, hour.text.count <= 2, (hour.text + minutes.text).allSatisfy(\.isNumber),
                  text[hour.range.upperBound..<minutes.range.lowerBound] == ":" else {
                return nil
            }
            return "\(hour.text):\(minutes.text)"
        }
    }

    // MARK: Dates

    /// Every dictated date that the rewrite writes with its month first, in that form.
    static func settlingDates(original: String, rewritten: String) -> String {
        let tokens = RepairTokenization.wordTokens(in: original)
        guard tokens.contains(where: { CalendarNames.months.contains($0.normalized) }) else { return original }
        return DictatedNumberAgreement().settlingDates(
            original: original,
            tokens: tokens,
            rewrittenTokens: RepairTokenization.wordTokens(in: rewritten),
            repeated: true
        )
    }

    private func settlingWrittenDates(
        original: String,
        tokens: [RepairWordToken],
        rewritten: String,
        rewrittenTokens: [RepairWordToken]
    ) -> String {
        settlingDates(original: original, tokens: tokens, rewrittenTokens: rewrittenTokens, repeated: false)
    }

    /// - Parameter repeated: Whether one written date stands for every time it was dictated.
    private func settlingDates(
        original: String,
        tokens: [RepairWordToken],
        rewrittenTokens: [RepairWordToken],
        repeated: Bool
    ) -> String {
        let writtenDays = rewrittenTokens.indices.dropLast().compactMap { index -> (month: String, day: String, value: Int)? in
            let day = rewrittenTokens[index + 1].text
            guard CalendarNames.months.contains(rewrittenTokens[index].normalized), day.prefix(while: \.isNumber).count <= 2,
                  day.first?.isNumber == true, let value = Int(day) ?? RepairNumberParsing.parsedOrdinalInteger(day) else {
                return nil
            }
            return (rewrittenTokens[index].normalized, day, value)
        }
        guard !writtenDays.isEmpty else { return original }

        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for (month, day, value) in writtenDays {
            for index in tokens.indices where tokens[index].normalized == month {
                let candidates = [index + 1..<index + 2, index + 1..<index + 3, index - 2..<index - 1, index - 3..<index - 1]
                guard let ordinal = candidates.first(where: { isOrdinal($0, in: tokens, value: value) }) else { continue }
                // A day said before the month moves behind it, where the model wrote it, and loses its article.
                let isBefore = ordinal.lowerBound < index
                let hasArticle = isBefore && ordinal.lowerBound > 0 && tokens[ordinal.lowerBound - 1].normalized == "the"
                let dictatedDate = isBefore ? ordinal.lowerBound - (hasArticle ? 1 : 0)..<index + 1 : ordinal
                let range = range(of: dictatedDate, in: tokens)
                guard !edits.contains(where: { $0.0.overlaps(range) }) else { continue }
                edits.append((range, isBefore ? "\(tokens[index].text) \(day)" : day))
                if !repeated { break }
            }
        }
        return NumberEvidenceRepairSupport.applying(edits, to: original)
    }

    private func isOrdinal(_ range: Range<Int>, in tokens: [RepairWordToken], value: Int?) -> Bool {
        guard range.lowerBound >= tokens.startIndex, range.upperBound <= tokens.endIndex,
              RepairNumberParsing.numericValue(for: tokens[range.upperBound - 1]) == nil else {
            return false
        }
        let text = tokens[range].map(\.text).joined(separator: " ")
        return RepairNumberParsing.parsedOrdinalInteger(text) == value
    }

    // MARK: Shared scales

    private struct WrittenFigure {
        let value: Int
        let digits: Range<String.Index>
        /// Where its currency starts, or the digits without one.
        let currencyStart: String.Index
    }

    /// Two numbers in a row often share the scale and the unit that are only said with the second one. The model then
    /// writes the scale with both, and the unit with either or both.
    private func settlingSharedScales(
        original: String,
        tokens: [RepairWordToken],
        rewritten: String,
        rewrittenTokens: [RepairWordToken]
    ) -> String {
        let written = writtenFigures(in: rewrittenTokens, text: rewritten)
        guard written.count > 1 else { return original }

        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for index in tokens.indices.dropLast(2)
        where NumeralContext.isJoiningWord(tokens[index + 1]) && mayBeNumber(tokens[index]) && mayBeNumber(tokens[index + 2]) {
            var end = index + 3
            while end < tokens.count, mayBeNumber(tokens[end]), isOneNumber(tokens[end - 1], tokens[end], in: original) { end += 1 }
            let second = tokens[(index + 2)..<end]
            guard let low = RepairNumberParsing.numericValue(for: tokens[index]), (1..<1_000).contains(low),
                  let scale = scale(of: second), let high = value(of: second),
                  case let scaledLow = low.multipliedReportingOverflow(by: scale), !scaledLow.overflow,
                  let pair = zip(written, written.dropFirst())
                    .first(where: { $0.value == scaledLow.partialValue && $1.value == high }) else {
                continue
            }
            // Only the figures come from the rewrite. Whether they are money is told by what was said.
            edits.append((
                range(of: index..<end, in: tokens),
                String(rewritten[pair.0.digits.lowerBound..<pair.1.currencyStart] + rewritten[pair.1.digits])
            ))
        }
        return NumberEvidenceRepairSupport.applying(edits, to: original)
    }

    private func value(of tokens: ArraySlice<RepairWordToken>) -> Int? {
        let words = tokens.map(\.text)
        return Int(words.joined()) ?? SpokenWholeNumber.value(of: words)
    }

    private func scale(of tokens: ArraySlice<RepairWordToken>) -> Int? {
        let groups = tokens.reversed().prefix { $0.text == "000" }
        if !groups.isEmpty {
            return groups.reduce(1) { scale, _ in
                scale.flatMap {
                    let next = $0.multipliedReportingOverflow(by: 1_000)
                    return next.overflow ? nil : next.partialValue
                }
            }
        }
        guard let last = tokens.last, NumeralContext.isBareScale(last),
              let unitText = RepairNumberParsing.spellOutString(for: 1) else {
            return nil
        }
        return RepairNumberParsing.parsedSpellOutInteger("\(unitText) \(last.text)")
    }

    private func writtenFigures(in tokens: [RepairWordToken], text: String) -> [WrittenFigure] {
        var figures: [WrittenFigure] = []
        var index = tokens.startIndex
        while index < tokens.endIndex {
            let start = index
            index += 1
            guard tokens[start].text.allSatisfy(\.isNumber) else { continue }
            while index < tokens.endIndex, tokens[index].text.count == 3, tokens[index].text.allSatisfy(\.isNumber),
                  text[tokens[index - 1].range.upperBound..<tokens[index].range.lowerBound] == "," {
                index += 1
            }
            guard let value = Int(tokens[start..<index].map(\.text).joined()) else { continue }
            let digits = range(of: start..<index, in: tokens)
            let symbol = CurrencyUnits.symbols.first { text[..<digits.lowerBound].hasSuffix($0) }
            let lowerBound = text.index(digits.lowerBound, offsetBy: -(symbol?.count ?? 0))
            let currencyStart = symbol == nil ? lowerBound : WrittenPrice.countryStart(before: lowerBound, in: text)
            figures.append(WrittenFigure(value: value, digits: digits, currencyStart: currencyStart))
        }
        return figures
    }

    private func isOneNumber(_ left: RepairWordToken, _ right: RepairWordToken, in text: String) -> Bool {
        let separator = text[left.range.upperBound..<right.range.lowerBound]
        return RepairNumberParsing.isNumberRunSeparator(between: left, and: right, in: text)
            || separator == "," && right.text.count == 3
    }

    // MARK: Corrections

    /// A number said right after another one replaces it when nothing else was said about it.
    /// The model then writes the second number in the place of the first.
    private func settlingCorrections(
        original: String,
        tokens: [RepairWordToken],
        rewritten: String,
        rewrittenTokens: [RepairWordToken]
    ) -> String {
        let numbers = dictatedNumbers(in: tokens, text: original)
        guard numbers.count > 1 else { return original }
        let written = Set(dictatedNumbers(in: rewrittenTokens, text: rewritten).map(\.value))
        let corrections = zip(numbers, numbers.dropFirst()).filter { !written.contains($0.value) && written.contains($1.value) }
        guard !corrections.isEmpty else { return original }

        let matches = RepairMatching.matchOriginalTokens(tokens, to: rewrittenTokens)
        lazy var roles = RepairTokenization.taggedTokens(in: original).map(\.tag)
        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for (first, second) in corrections {
            guard let firstGap = gap(around: first.tokens, matches: matches, count: tokens.count, writtenCount: rewrittenTokens.count),
                  let secondGap = gap(around: second.tokens, matches: matches, count: tokens.count, writtenCount: rewrittenTokens.count),
                  firstGap.dictated.upperBound <= secondGap.dictated.lowerBound,
                  dictatedNumbers(in: Array(rewrittenTokens[firstGap.written]), text: rewritten).map(\.value) == [second.value],
                  dictatedNumbers(in: Array(rewrittenTokens[secondGap.written]), text: rewritten).isEmpty,
                  !turnsDown(second.tokens.lowerBound, after: first.tokens.upperBound, tokens: tokens, roles: roles, in: original) else {
                continue
            }
            let unitIndex = second.tokens.upperBound
            let hasUnit = unitIndex < tokens.count && CurrencyUnits.unit(for: tokens[unitIndex].normalized) != nil
            edits.append((range(of: first.tokens, in: tokens), String(second.value) + (hasUnit ? " " + tokens[unitIndex].text : "")))
            edits.append((range(of: second.tokens.lowerBound..<(hasUnit ? unitIndex + 1 : unitIndex), in: tokens), ""))
        }
        return NumberEvidenceRepairSupport.applying(edits, to: original)
    }

    private func turnsDown(
        _ index: Int,
        after start: Int,
        tokens: [RepairWordToken],
        roles: [LexicalRole?],
        in text: String
    ) -> Bool {
        if [.conjunction, .preposition].contains(roles[index - 1]) { return true }
        var position = index - 1
        while position >= start, text[tokens[position].range.upperBound..<tokens[position + 1].range.lowerBound].allSatisfy(\.isWhitespace) {
            if Self.negations.contains(tokens[position].normalized) { return true }
            position -= 1
        }
        return false
    }

    private func dictatedNumbers(in tokens: [RepairWordToken], text: String) -> [DictatedNumber] {
        var numbers: [DictatedNumber] = []
        for run in NumberEvidenceRunAnalysis.contiguousNumberRuns(in: tokens, sourceText: text) {
            guard let start = tokens.firstIndex(where: { $0.range == run[0].range }),
                  let evidence = NumberEvidence.components(in: run),
                  evidence.count == 1, case let .value(value) = evidence[0] else {
                continue
            }
            numbers.append(DictatedNumber(tokens: start..<start + run.count, value: value))
        }
        return numbers
    }

    /// The unmatched words around a number, and the unmatched words the model wrote in their place.
    private func gap(
        around run: Range<Int>,
        matches: [Int: Int],
        count: Int,
        writtenCount: Int
    ) -> (dictated: Range<Int>, written: Range<Int>)? {
        guard run.allSatisfy({ matches[$0] == nil }),
              let left = (0..<run.lowerBound).last(where: { matches[$0] != nil }),
              let writtenLeft = matches[left] else {
            return nil
        }
        let right = (run.upperBound..<count).first { matches[$0] != nil }
        return (left + 1..<(right ?? count), writtenLeft + 1..<(right.flatMap { matches[$0] } ?? writtenCount))
    }

    private func range(of run: Range<Int>, in tokens: [RepairWordToken]) -> Range<String.Index> {
        tokens[run.lowerBound].range.lowerBound..<tokens[run.upperBound - 1].range.upperBound
    }
}
