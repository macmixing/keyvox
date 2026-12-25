import Foundation

enum RepairMatching {
    static func matchOriginalTokens(
        _ originalTokens: [RepairWordToken],
        to rewrittenTokens: [RepairWordToken]
    ) -> [Int: Int] {
        // Comparing small numbers instead of words keeps every step of the table cheap.
        var identifiers: [String: Int32] = [:]
        func identifier(for token: RepairWordToken) -> Int32 {
            if let identifier = identifiers[token.normalized] { return identifier }
            let identifier = Int32(identifiers.count)
            identifiers[token.normalized] = identifier
            return identifier
        }
        let original = originalTokens.map(identifier)
        let rewritten = rewrittenTokens.map(identifier)

        // A shared opening always pairs up one to one, so only the words after it need the table.
        let openingCount = zip(original, rewritten).prefix { $0 == $1 }.count
        var matches = Dictionary(uniqueKeysWithValues: (0..<openingCount).map { ($0, $0) })
        let skipsOriginal = originalSkips(original[openingCount...], rewritten[openingCount...])

        let width = rewritten.count - openingCount
        var originalIndex = openingCount
        var rewrittenIndex = openingCount
        while originalIndex < original.count, rewrittenIndex < rewritten.count {
            if original[originalIndex] == rewritten[rewrittenIndex] {
                matches[originalIndex] = rewrittenIndex
                originalIndex += 1
                rewrittenIndex += 1
            } else if skipsOriginal[(originalIndex - openingCount) * width + rewrittenIndex - openingCount] {
                originalIndex += 1
            } else {
                rewrittenIndex += 1
            }
        }

        return matches
    }

    /// For each pair of differing words, row by original word, whether the longest shared sequence
    /// goes on by skipping the original word rather than the rewritten one.
    private static func originalSkips(_ original: ArraySlice<Int32>, _ rewritten: ArraySlice<Int32>) -> [Bool] {
        let width = rewritten.count
        guard !original.isEmpty, width > 0 else { return [] }

        var skips = Array(repeating: false, count: original.count * width)
        var lengths = Array(repeating: Int32(0), count: width + 1)
        let rewritten = Array(rewritten)
        for (row, originalWord) in original.enumerated().reversed() {
            // Holds the row below until each cell is overwritten with its value for this row.
            var diagonal: Int32 = 0
            for column in stride(from: width - 1, through: 0, by: -1) {
                let below = lengths[column]
                if originalWord == rewritten[column] {
                    lengths[column] = diagonal + 1
                } else if below >= lengths[column + 1] {
                    skips[row * width + column] = true
                } else {
                    lengths[column] = lengths[column + 1]
                }
                diagonal = below
            }
        }
        return skips
    }

    static func containsWord(_ word: String, in normalizedText: String) -> Bool {
        let pattern = #"(?<![A-Za-z0-9])"# + NSRegularExpression.escapedPattern(for: word) + #"(?![A-Za-z0-9])"#
        return (try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]))?
            .firstMatch(
                in: normalizedText,
                options: [],
                range: NSRange(normalizedText.startIndex..<normalizedText.endIndex, in: normalizedText)
            ) != nil
    }

    static func replacingMatches(
        in text: String,
        pattern: String,
        options: NSRegularExpression.Options,
        replacement: (NSTextCheckingResult, NSString) -> String?
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return text
        }

        let nsText = text as NSString
        let matches = regex.matches(
            in: text,
            options: [],
            range: NSRange(location: 0, length: nsText.length)
        )
        guard !matches.isEmpty else { return text }

        var repaired = text
        for match in matches.reversed() {
            guard let range = Range(match.range, in: repaired),
                  let replacementText = replacement(match, nsText) else {
                continue
            }
            repaired.replaceSubrange(range, with: replacementText)
        }
        return repaired
    }

    static func inspectingMatches(
        in text: String,
        pattern: String,
        options: NSRegularExpression.Options,
        inspect: (NSTextCheckingResult, NSString) -> Void
    ) {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return
        }

        let nsText = text as NSString
        let matches = regex.matches(
            in: text,
            options: [],
            range: NSRange(location: 0, length: nsText.length)
        )
        for match in matches {
            inspect(match, nsText)
        }
    }
}
