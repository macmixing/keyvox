import Foundation

/// A dictionary entry taken apart into its words and the marks around them, and how a rewrite has to write it.
struct DictionaryWordSpelling {
    /// Marks in front of the first word, such as the dot of a file type.
    private let opening: String
    /// Everything from the first word to the last.
    private let words: String
    /// Marks after the last word, such as the signs in the name of a programming language.
    private let closing: String
    /// Whether the entry takes a capital when a sentence starts with it.
    private let capitalizesInSentence: Bool
    /// Stands for an emoji the model only wrote a part of.
    private static let unreadableCharacter: Character = "\u{FFFD}"

    init?(_ entry: String) {
        let tokens = RepairTokenization.wordTokens(in: entry)
        guard let first = tokens.first, let last = tokens.last else { return nil }
        opening = String(entry[..<first.range.lowerBound])
        words = String(entry[first.range.lowerBound..<last.range.upperBound])
        closing = String(entry[last.range.upperBound...])
        capitalizesInSentence = Self.capitalizesInSentence(entry)
    }

    /// An entry with a capital in its first word, or a digit in front, keeps that spelling everywhere.
    static func capitalizesInSentence(_ entry: String) -> Bool {
        entry.first?.isLetter == true
            && !entry.prefix { !$0.isWhitespace }.contains(where: \.isUppercase)
    }

    /// The text to write in place of an entry, or nil when it is spelled right.
    /// - Parameters:
    ///   - range: The words of the entry in `text`, with their ending.
    ///   - endingLength: How many letters of the last word are not part of the entry.
    ///   - isMidSentence: Whether the words cannot be the start of a sentence.
    ///   - hasDictatedComma: Whether the dictation has a comma after the entry.
    func edit(
        at range: Range<String.Index>,
        endingLength: Int,
        isMidSentence: Bool,
        hasDictatedComma: Bool,
        in text: String
    ) -> (range: Range<String.Index>, text: String)? {
        // A single quote in front of a word counts as a part of it.
        let quote = text[range].prefix { RepairTokenization.isApostrophe($0) && !words.hasPrefix(String($0)) }
        let range = quote.endIndex..<range.upperBound
        let ending = ending(ofLength: endingLength, in: text[range])
        let current = text[range.lowerBound..<ending.startIndex]
        guard !current.contains(where: \.isNewline) else { return nil }

        let keepsCapital = capitalizesInSentence && !isMidSentence && String(current).startsWithCapital
        let spelled = keepsCapital ? words.capitalizingFirstLetter() : words
        let missingOpening = text[..<range.lowerBound].hasSuffix(opening) ? "" : opening
        let following = text[range.upperBound...]
        let missingClosing = following.hasPrefix(closing) ? "" : closing
        guard spelled != current || !missingOpening.isEmpty || !missingClosing.isEmpty else { return nil }

        var replaced = following.prefix(0)
        if !missingClosing.isEmpty {
            // What the rewrite left of the closing marks, or the period it ended the sentence with instead of them.
            let isSentenceMark = missingClosing.allSatisfy(SentencePunctuation.isTerminator)
            replaced = following.prefix {
                missingClosing.contains($0) || $0 == Self.unreadableCharacter || isSentenceMark && $0 == "."
            }
            while replaced.last?.isWhitespace == true { replaced.removeLast() }
        } else if !hasDictatedComma, current.contains(","), !words.contains(",") {
            // The rewrite took the words of the entry for a list, which goes on with one more comma.
            replaced = following.prefix { $0 == "," }
        }
        return (range.lowerBound..<replaced.endIndex, missingOpening + spelled + ending + missingClosing)
    }

    /// The letters after the entry with their apostrophe.
    private func ending(ofLength length: Int, in written: Substring) -> Substring {
        if length == 0, words.last.map({ !$0.isLetter && !$0.isNumber }) == true { return written.suffix(0) }
        var start = written.endIndex
        var remaining = length
        while start > written.startIndex {
            let previous = written.index(before: start)
            if written[previous].isLetter || written[previous].isNumber {
                guard remaining > 0 else { break }
                remaining -= 1
            }
            start = previous
        }
        return written[start...]
    }
}
