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

    static func scale(of word: String) -> Int? {
        scales[word]
    }

    static func isScale(_ token: RepairWordToken) -> Bool {
        scales[token.normalized] != nil
    }

    static func isScale(_ value: Decimal) -> Bool {
        scales.values.contains { Decimal($0) == value }
    }

    static func isConnector(_ token: RepairWordToken) -> Bool {
        token.normalized == connector
    }

    /// - Parameter impliesOne: Whether the words follow an article that stands for one, so they can start with a scale.
    static func value(ofWords words: [String], impliesOne: Bool) -> Int? {
        var total = 0
        var group = impliesOne && words.first.flatMap(scale(of:)) != nil ? 1 : 0
        var smallestScale = Int.max
        var previous: String?

        for word in words {
            if word == connector {
                guard let previous, scales[previous] != nil else { return nil }
            } else if let scale = scales[word] {
                guard group > 0, previous != connector, scale < smallestScale else { return nil }
                if scale == 100 {
                    guard group < 100 else { return nil }
                    group *= scale
                } else {
                    guard let sum = adding(group, times: scale, to: total) else { return nil }
                    total = sum
                    group = 0
                    smallestScale = scale
                }
            } else if let value = Int(word), value >= 1_000 {
                // Digits that already hold their thousands, alone or after spoken hundreds of the same thousands.
                guard total == 0, group.isMultiple(of: 100) else { return nil }
                var scale = 1_000
                while value / scale >= 1_000 { scale *= 1_000 }
                guard let sum = adding(group, times: scale, to: value) else { return nil }
                total = sum
                group = 0
                smallestScale = 0
            } else {
                guard smallestScale > 0,
                      let value = Int(word) ?? RepairNumberParsing.parsedSpellOutInteger(word),
                      value > 0 else {
                    return nil
                }
                let completesTens = value < 10 && Int(word) == nil && group % 100 >= 20 && group.isMultiple(of: 10)
                guard group == 0 || (group.isMultiple(of: 100) && value < 100) || completesTens else { return nil }
                group += value
            }
            previous = word
        }

        guard let previous, previous != connector else { return nil }
        return adding(group, times: 1, to: total)
    }

    private static func adding(_ group: Int, times scale: Int, to total: Int) -> Int? {
        let scaled = group.multipliedReportingOverflow(by: scale)
        let sum = total.addingReportingOverflow(scaled.partialValue)
        return scaled.overflow || sum.overflow ? nil : sum.partialValue
    }
}
