import Foundation

/// A clock time said by its distance to the hour, which a rewrite can write as hours and minutes.
struct SpokenClockTime {
    private static let fractions = ["half": 30, "quarter": 15]
    private static let wordsAfterHour: Set<String> = ["past", "after"]
    private static let wordsBeforeHour: Set<String> = ["to", "till", "til", "before", "of"]
    private static let minuteWords: Set<String> = ["minute", "minutes"]
    private static let hours = 1...12
    /// Hours with a name of their own.
    private static let namedHours: Set<String> = ["noon", "midnight"]

    let range: Range<String.Index>
    let text: String
    /// Whether the words cannot mean anything else. A number of minutes can also open a range.
    let isCertain: Bool

    static func mayOccur(in tokens: [RepairWordToken]) -> Bool {
        tokens.contains { fractions[$0.normalized] != nil || wordsAfterHour.contains($0.normalized) || wordsBeforeHour.contains($0.normalized) }
    }

    static func all(in tokens: [RepairWordToken]) -> [SpokenClockTime] {
        tokens.indices.compactMap { index in
            guard index > tokens.startIndex, let hour = hour(tokens[index]) else { return nil }
            let relation = tokens[index - 1].normalized
            // Without a word between them, half an hour is said after the hour it names.
            if fractions[relation] == 30 { return time(from: index - 1, to: index, in: tokens, minutes: hour * 60 + 30, isCertain: false) }

            let isAfter = wordsAfterHour.contains(relation)
            guard isAfter || wordsBeforeHour.contains(relation), index > tokens.startIndex + 1 else { return nil }
            var start = index - 2
            let distance: Int
            let isFraction = fractions[tokens[start].normalized] != nil
            if let fraction = fractions[tokens[start].normalized] {
                distance = fraction
                if start > tokens.startIndex, tokens[start - 1].normalized == "a" { start -= 1 }
            } else {
                if minuteWords.contains(tokens[start].normalized) { start -= 1 }
                let words = (max(tokens.startIndex, start - 1)..<start + 1).filter { RepairNumberParsing.numericValue(for: tokens[$0]) != nil }
                guard let number = [words, words.suffix(1)].lazy.compactMap({ words in
                    SpokenWholeNumber.value(of: words.map { tokens[$0].text }).map { (words[0], $0) }
                }).first, (1...29).contains(number.1) else {
                    return nil
                }
                (start, distance) = number
            }
            return time(
                from: start,
                to: index,
                in: tokens,
                minutes: hour * 60 + (isAfter ? distance : -distance),
                isCertain: isFraction
            )
        }
    }

    private static func hour(_ token: RepairWordToken) -> Int? {
        if namedHours.contains(token.normalized) { return hours.upperBound }
        return RepairNumberParsing.numericValue(for: token).flatMap { hours.contains($0) ? $0 : nil }
    }

    private static func time(from start: Int, to end: Int, in tokens: [RepairWordToken], minutes: Int, isCertain: Bool) -> SpokenClockTime {
        let hour = (minutes / 60 + 11) % 12 + 1
        return SpokenClockTime(
            range: tokens[start].range.lowerBound..<tokens[end].range.upperBound,
            text: "\(hour):" + String(format: "%02d", minutes % 60),
            isCertain: isCertain
        )
    }
}
