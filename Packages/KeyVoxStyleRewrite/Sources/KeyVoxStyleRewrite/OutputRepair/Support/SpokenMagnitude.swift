import Foundation

/// Millions and up, which are written as a figure and a word instead of a row of zeros.
enum SpokenMagnitude {
    private static let magnitudes: [(word: String, value: Int)] = {
        var magnitudes: [(String, Int)] = []
        var value = 1_000_000
        while true {
            if let word = RepairNumberParsing.spellOutString(for: value)?.split(separator: " ").last {
                magnitudes.append((String(word), value))
            }
            let next = value.multipliedReportingOverflow(by: 1_000)
            guard !next.overflow else { return magnitudes.reversed() }
            value = next.partialValue
        }
    }()

    /// Matches when a magnitude word follows, so the figure before it is only part of the number.
    static let followingPattern = "(?:\\s+(?:" + magnitudes.map(\.word).joined(separator: "|") + ")\\b)"

    static func isMagnitude(_ token: RepairWordToken) -> Bool {
        magnitudes.contains { $0.word == token.normalized }
    }

    /// Nil when the value is too small for a magnitude word or needs more than one decimal place.
    static func text(for value: Int) -> String? {
        guard let magnitude = magnitudes.first(where: { value >= $0.value }) else { return nil }
        let tenths = value / (magnitude.value / 10)
        guard tenths * (magnitude.value / 10) == value else { return nil }
        let figure = tenths.isMultiple(of: 10) ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
        return "\(figure) \(magnitude.word)"
    }
}
