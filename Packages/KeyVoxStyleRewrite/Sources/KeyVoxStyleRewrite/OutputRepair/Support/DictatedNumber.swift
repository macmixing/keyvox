import Foundation

/// A number or a clock time in a text, whichever way it is written.
struct DictatedNumber {
    private static let clockSeparator = ":"

    let tokens: Range<Int>
    let value: Int
    /// The minutes of a clock time, whose value is its hour.
    var minutes: Int?

    /// Whether both are the same number, or the same time with the minutes of a full hour left out.
    func agrees(with other: DictatedNumber) -> Bool {
        value == other.value && (minutes ?? 0) == (other.minutes ?? 0)
    }

    static func mayStart(with token: RepairWordToken) -> Bool {
        token.text.allSatisfy(\.isNumber) || RepairNumberParsing.canStartSpellOutIntegerParsing(token.text)
    }

    static func mayBeSeveral(in tokens: [RepairWordToken]) -> Bool {
        tokens.lazy.filter(mayStart).prefix(2).count == 2
    }

    static func isClockTime(hour: RepairWordToken, minutes: RepairWordToken, in text: String) -> Bool {
        minutes.text.count == 2 && hour.text.count <= 2 && (hour.text + minutes.text).allSatisfy(\.isNumber)
            && text[hour.range.upperBound..<minutes.range.lowerBound] == clockSeparator
    }

    /// Both parts of a clock time as one word, so neither is taken for a number of its own.
    static func joiningClockTimes(_ tokens: [RepairWordToken], in text: String) -> [RepairWordToken] {
        var joined: [RepairWordToken] = []
        for token in tokens {
            guard let hour = joined.last, isClockTime(hour: hour, minutes: token, in: text) else {
                joined.append(token)
                continue
            }
            let range = hour.range.lowerBound..<token.range.upperBound
            joined[joined.count - 1] = RepairWordToken(text: String(text[range]), normalized: String(text[range]), range: range)
        }
        return joined
    }

    /// Every number of a text whose clock times are joined.
    static func all(in tokens: [RepairWordToken], text: String) -> [DictatedNumber] {
        var numbers = tokens.indices.compactMap { index -> DictatedNumber? in
            let parts = tokens[index].text.split(separator: clockSeparator).compactMap { Int($0) }
            guard parts.count == 2 else { return nil }
            return DictatedNumber(tokens: index..<index + 1, value: parts[0], minutes: parts[1])
        }
        for run in NumberEvidenceRunAnalysis.contiguousNumberRuns(in: tokens, sourceText: text) {
            guard let start = tokens.firstIndex(where: { $0.range == run[0].range }),
                  let evidence = NumberEvidence.components(in: run),
                  evidence.count == 1, case let .value(value) = evidence[0] else {
                continue
            }
            numbers.append(DictatedNumber(tokens: start..<start + run.count, value: value))
        }
        return numbers.sorted { $0.tokens.lowerBound < $1.tokens.lowerBound }
    }
}
