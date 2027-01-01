import Foundation

/// A dictionary entry as it stands in the dictated text.
struct DictatedDictionaryWord {
    /// The entry the way the user wrote it.
    let entry: String
    /// The words of the dictated text it takes up, with an ending such as a plural.
    let tokens: Range<Int>
    /// Whether a sentence starts with the entry, where any word has a capital.
    let startsSentence: Bool

    /// Whether the entry has more capitals than a sentence gives its first word, or other marks.
    var isCapitalizedInside: Bool {
        !entry.lowercasingFirstLetter().allSatisfy(\.isLowercase)
    }

    /// Endings the dictionary leaves on an entry, as they are spelled without an apostrophe.
    static let endings = ["s", "es"]

    /// Every entry the text holds, in order. Two entries never share a word, and the longer one wins.
    static func all(of entries: [String], in text: String, tokens: [RepairWordToken]) -> [DictatedDictionaryWord] {
        var found: [DictatedDictionaryWord] = []
        for entry in Set(entries) {
            // The dictation starts a sentence with a capital, also when the entry has none.
            for spelling in DictionaryWordSpelling.capitalizesInSentence(entry) ? [entry, entry.capitalizingFirstLetter()] : [entry] {
                var start = text.startIndex
                while let range = text.range(of: spelling, options: .literal, range: start..<text.endIndex) {
                    start = range.upperBound
                    if let words = words(in: range, of: text, tokens: tokens) {
                        let gapStart = words.lowerBound > 0 ? tokens[words.lowerBound - 1].range.upperBound : text.startIndex
                        let startsSentence = words.lowerBound == 0
                            || SentencePunctuation.endsSentence(in: text[gapStart..<range.lowerBound])
                        found.append(DictatedDictionaryWord(entry: entry, tokens: words, startsSentence: startsSentence))
                    }
                }
            }
        }
        // The marks of an entry count as well, so an entry never loses to the same words without them.
        found.sort { ($0.tokens.count, $0.entry.count, $1.entry) > ($1.tokens.count, $1.entry.count, $0.entry) }
        return found.reduce(into: [DictatedDictionaryWord]()) { kept, word in
            if !kept.contains(where: { $0.tokens.overlaps(word.tokens) }) { kept.append(word) }
        }.sorted { $0.tokens.lowerBound < $1.tokens.lowerBound }
    }

    /// The words an entry takes up, or nil when it is only a part of a longer word.
    private static func words(in range: Range<String.Index>, of text: String, tokens: [RepairWordToken]) -> Range<Int>? {
        guard let first = tokens.firstIndex(where: { $0.range.upperBound > range.lowerBound }),
              tokens[first].range.lowerBound >= range.lowerBound,
              let last = tokens[first...].lastIndex(where: { $0.range.lowerBound < range.upperBound }) else {
            return nil
        }
        let ending = text[range.upperBound..<max(range.upperBound, tokens[last].range.upperBound)]
            .filter { $0.isLetter || $0.isNumber }
        return ending.isEmpty || endings.contains(ending) ? first..<last + 1 : nil
    }
}
