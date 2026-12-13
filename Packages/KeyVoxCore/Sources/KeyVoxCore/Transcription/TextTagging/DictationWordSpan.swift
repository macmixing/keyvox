import Foundation

/// The runtime counterpart of the pronunciation table's phrases.py word offsets.
public struct DictationWordSpan: Sendable, Equatable {
    public let range: NSRange
    /// UTF-16 gap from the previous word, including the single terminal mark and whitespace.
    public let boundary: NSRange?
    public let followsEllipsis: Bool

    // Python's Unicode \w includes letters, numbers and underscore. Only quote
    // pairing counts the underscore as a word character.
    private static let wordPattern = try? NSRegularExpression(
        pattern: #"[\p{L}\p{N}]+(?:['’][\p{L}\p{N}]+)*"#
    )
    private static let quotePattern = try? NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}_])['‘](?=[\p{L}\p{N}_])[^\n]*?(?<=[\p{L}\p{N}_])['’](?![\p{L}\p{N}_])"#
    )
    private static let terminals: Set<String> = [".", "?", "!"]

    /// The lexicon receives case-folded keys with straight apostrophes. Ranges
    /// always refer to the unmodified text, including any curly apostrophes.
    public static func tokenize(
        _ text: String,
        includesApostrophe: (String) -> Bool = { _ in false }
    ) -> [DictationWordSpan] {
        guard let wordPattern, let quotePattern else { return [] }
        let source = text as NSString
        let fullRange = NSRange(location: 0, length: source.length)
        var quotes = Set<Int>()
        for pair in quotePattern.matches(in: text, range: fullRange) {
            quotes.insert(pair.range.location)
            quotes.insert(NSMaxRange(pair.range) - 1)
        }

        func belongsToWord(at index: Int, candidate: NSRange) -> Bool {
            guard !quotes.contains(index) else { return false }
            let unit = source.character(at: index)
            guard unit == "'".utf16.first || unit == "’".utf16.first else { return false }
            let key = source.substring(with: candidate)
                .replacingOccurrences(of: "’", with: "'")
                .folding(options: .caseInsensitive, locale: nil)
            return includesApostrophe(key)
        }

        var words: [Self] = []
        var previousEnd = 0
        for match in wordPattern.matches(in: text, range: fullRange) {
            var start = match.range.location
            var end = NSMaxRange(match.range)
            if start > 0, belongsToWord(at: start - 1, candidate: NSRange((start - 1)..<end)) {
                start -= 1
            }
            if end < source.length, belongsToWord(at: end, candidate: NSRange(start...end)) {
                end += 1
            }

            let gap = NSRange(previousEnd..<start)
            let separator = source.substring(with: gap)
            let terminal = separator.trimmingCharacters(in: .whitespacesAndNewlines)
            words.append(Self(
                range: NSRange(start..<end),
                boundary: !words.isEmpty && terminals.contains(terminal) ? gap : nil,
                followsEllipsis: separator.contains("…") || separator.contains("...")
            ))
            previousEnd = end
        }
        return words
    }
}
