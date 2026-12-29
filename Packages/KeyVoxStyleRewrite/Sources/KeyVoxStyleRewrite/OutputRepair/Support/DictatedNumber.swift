import Foundation

/// A number or a clock time in a text, whichever way it is written.
struct DictatedNumber {
    private static let clockSeparator = ":"
    private static let hours = 1...12
    /// Fewer minutes are never said right after the hour without a word between them.
    private static let spokenMinutes = 10...59

    let tokens: Range<Int>
    let value: Int
    /// The minutes of a clock time, whose value is its hour.
    var minutes: Int?

    /// Whether both are the same number, or the same time with its colon or the minutes of a full hour left out.
    func agrees(with other: DictatedNumber) -> Bool {
        value == other.value && (minutes ?? 0) == (other.minutes ?? 0) || digits == other.digits
    }

    private var digits: Int {
        minutes.map { value * 100 + $0 } ?? value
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
            guard let start = tokens.firstIndex(where: { $0.range == run[0].range }) else { continue }
            let range = start..<start + run.count
            if let (hour, minutes) = spokenClockTime(in: run) {
                numbers.append(DictatedNumber(tokens: range, value: hour, minutes: minutes))
            } else if let evidence = NumberEvidence.components(in: run), evidence.count == 1, case let .value(value) = evidence[0] {
                numbers.append(DictatedNumber(tokens: range, value: value))
            }
        }
        return numbers.sorted { $0.tokens.lowerBound < $1.tokens.lowerBound }
    }

    /// An hour said together with its minutes, each as a number word.
    private static func spokenClockTime(in run: [RepairWordToken]) -> (hour: Int, minutes: Int)? {
        guard run.count == 2 || run.count == 3, !run.contains(where: { $0.text.contains(where: \.isNumber) }),
              let hour = RepairNumberParsing.numericValue(for: run[0]), hours.contains(hour),
              let minutes = SpokenWholeNumber.value(of: run.dropFirst().map(\.text)), spokenMinutes.contains(minutes) else {
            return nil
        }
        return (hour, minutes)
    }
}
