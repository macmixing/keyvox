import Foundation

/// A dictionary entry as it stands in the dictated text.
struct DictatedDictionaryWord {
    /// The entry the way the user wrote it.
    let entry: String
    /// The words of the dictated text it takes up, with an ending such as a plural.
    let tokens: Range<Int>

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
                        found.append(DictatedDictionaryWord(entry: entry, tokens: words))
                    }
                }
            }
        }
        found.sort { ($0.tokens.lowerBound, -$0.tokens.count, $0.entry) < ($1.tokens.lowerBound, -$1.tokens.count, $1.entry) }
        return found.reduce(into: []) { kept, word in
            if kept.last.map({ $0.tokens.upperBound <= word.tokens.lowerBound }) ?? true { kept.append(word) }
        }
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
