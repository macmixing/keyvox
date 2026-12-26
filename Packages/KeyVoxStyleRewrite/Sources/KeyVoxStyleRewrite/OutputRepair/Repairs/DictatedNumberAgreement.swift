import Foundation
import KeyVoxLinguistics

/// Marks the numbers the model was right to write differently, by putting its form into the dictated text the
/// number repairs compare with. Covers dates said as ordinals and numbers the speaker corrected.
struct DictatedNumberAgreement {
    private struct DictatedNumber {
        let tokens: Range<Int>
        let value: Int
    }

    private static let monthNames: Set<String> = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return Set((formatter.monthSymbols + formatter.shortMonthSymbols).map { $0.lowercased() })
    }()

    func settled(original: String, rewritten: String) -> String {
        let tokens = RepairTokenization.wordTokens(in: original)
        // Reading a number is slow, so most dictations are ruled out by their words alone.
        guard tokens.contains(where: { Self.monthNames.contains($0.normalized) })
                || tokens.lazy.filter(mayBeNumber).prefix(2).count == 2 else {
            return original
        }
        let rewrittenTokens = RepairTokenization.wordTokens(in: rewritten)
        let datesSettled = settlingDates(original: original, tokens: tokens, rewrittenTokens: rewrittenTokens)
        return settlingCorrections(
            original: datesSettled,
            tokens: datesSettled == original ? tokens : RepairTokenization.wordTokens(in: datesSettled),
            rewritten: rewritten,
            rewrittenTokens: rewrittenTokens
        )
    }

    private func mayBeNumber(_ token: RepairWordToken) -> Bool {
        token.text.allSatisfy(\.isNumber) || RepairNumberParsing.canStartSpellOutIntegerParsing(token.text)
    }

    // MARK: Dates

    private func settlingDates(original: String, tokens: [RepairWordToken], rewrittenTokens: [RepairWordToken]) -> String {
        let writtenDays = rewrittenTokens.indices.dropLast().compactMap { index -> (month: String, day: String)? in
            let day = rewrittenTokens[index + 1].text
            guard Self.monthNames.contains(rewrittenTokens[index].normalized), day.count <= 2, day.allSatisfy(\.isNumber) else {
                return nil
            }
            return (rewrittenTokens[index].normalized, day)
        }
        guard !writtenDays.isEmpty else { return original }

        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for (month, day) in writtenDays {
            for index in tokens.indices where tokens[index].normalized == month {
                let candidates = [index + 1..<index + 2, index + 1..<index + 3, index - 2..<index - 1, index - 3..<index - 1]
                guard let ordinal = candidates.first(where: { isOrdinal($0, in: tokens, value: Int(day)) }) else { continue }
                let range = tokens[ordinal.lowerBound].range.lowerBound..<tokens[ordinal.upperBound - 1].range.upperBound
                guard !edits.contains(where: { $0.0.overlaps(range) }) else { continue }
                edits.append((range, day))
                break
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
                  roles[second.tokens.lowerBound - 1] != .conjunction,
                  secondGap.dictated.allSatisfy({ index in
                      second.tokens.contains(index) || roles[index] != .noun
                          || tokens[first.tokens.upperBound..<secondGap.dictated.lowerBound].contains { $0.normalized == tokens[index].normalized }
                  }) else {
                continue
            }
            edits.append((range(of: first.tokens, in: tokens), String(second.value)))
            edits.append((range(of: second.tokens, in: tokens), ""))
        }
        return NumberEvidenceRepairSupport.applying(edits, to: original)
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
