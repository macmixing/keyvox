import Foundation

/// Reads words that together say one whole number. Words that only sit next to each other, such as a time followed
/// by a price, are separate numbers and have no value together.
enum SpokenCardinal {
    private static let connector = "and"

    private static let scales: [String: Int] = {
        var scales: [String: Int] = [:]
        var scale = 100
        while true {
            let words = (RepairNumberParsing.spellOutString(for: scale) ?? "").split(separator: " ")
            guard words.count == 2 else { return scales }
            scales[String(words[1])] = scale
            let next = scale.multipliedReportingOverflow(by: scale == 100 ? 10 : 1_000)
            guard !next.overflow else { return scales }
            scale = next.partialValue
        }
    }()

    static let scalePattern = scales.keys.sorted()
        .map { NSRegularExpression.escapedPattern(for: $0) }
        .joined(separator: "|")

    static func isScale(_ token: RepairWordToken) -> Bool {
        scales[token.normalized] != nil
    }

    static func isConnector(_ token: RepairWordToken) -> Bool {
        token.normalized == connector
    }

    /// - Parameter impliesOne: Whether the words follow an article that stands for one, so they can start with a scale.
    static func value(of tokens: [RepairWordToken], impliesOne: Bool) -> Int? {
        var total = 0
        var group = impliesOne && tokens.first.map(isScale) == true ? 1 : 0
        var smallestScale = Int.max
        var previous: RepairWordToken?

        for token in tokens {
            if isConnector(token) {
                guard let previous, isScale(previous) else { return nil }
            } else if let scale = scales[token.normalized] {
                guard group > 0, previous.map(isConnector) != true, scale < smallestScale else { return nil }
                if scale == 100 {
                    guard group < 100 else { return nil }
                    group *= scale
                } else {
                    let scaled = group.multipliedReportingOverflow(by: scale)
                    let sum = total.addingReportingOverflow(scaled.partialValue)
                    guard !scaled.overflow, !sum.overflow else { return nil }
                    total = sum.partialValue
                    group = 0
                    smallestScale = scale
                }
            } else {
                guard let value = RepairNumberParsing.parsedSpellOutInteger(token.text), (1..<100).contains(value) else {
                    return nil
                }
                let completesTens = value < 10 && group % 100 >= 20 && group.isMultiple(of: 10)
                guard group.isMultiple(of: 100) || completesTens else { return nil }
                group += value
            }
            previous = token
        }

        guard let previous, !isConnector(previous) else { return nil }
        let sum = total.addingReportingOverflow(group)
        return sum.overflow ? nil : sum.partialValue
    }
}
