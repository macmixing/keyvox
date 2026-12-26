import Foundation

/// The spacing and punctuation between two words.
enum WordSeparator {
    private static let plainMarks: Set<Character> = [".", ",", "!", "?", "…", ";", ":"]
    private static let sentenceEnds: Set<Character> = [".", "!", "?", "…"]
    /// Marks that may stand between the end of a sentence and the next word.
    private static let marksBeforeSentence: Set<Character> = ["\"", "'", "”", "’", ")", "]", "}", "-", "•", "*"]

    /// When words go, the strongest of the marks around them stays.
    static func strongest(_ separators: [String]) -> String {
        separators.enumerated()
            .max { (strength($0.element), -$0.offset) < (strength($1.element), -$1.offset) }?
            .element ?? ""
    }

    static func endsSentence(_ separator: String) -> Bool {
        separator.contains { sentenceEnds.contains($0) || $0.isNewline }
    }

    /// Whether a word placed after this text opens a sentence.
    static func startsSentence(after text: Substring) -> Bool {
        for character in text.reversed() {
            if character.isNewline { return true }
            if character.isWhitespace || marksBeforeSentence.contains(character) { continue }
            return sentenceEnds.contains(character)
        }
        return true
    }

    /// Whether the word after it is a list item, which needs no capital.
    static func opensListLine(_ separator: String) -> Bool {
        guard let lineBreak = separator.lastIndex(where: \.isNewline) else { return false }
        return !separator[lineBreak...].allSatisfy(\.isWhitespace)
    }

    /// Splits the one separator of the rewrite into the two a restored phrase needs, taken from how it was dictated.
    /// Line breaks, list markers, and marks that come in pairs stay the way the rewrite has them.
    static func around(
        phrase: (left: String, right: String),
        rewrite: String,
        opensText: Bool,
        endsText: Bool
    ) -> (left: String, right: String) {
        if opensText {
            return (rewrite, phrase.right)
        }
        if endsText {
            let hasMark = phrase.right.contains { plainMarks.contains($0) }
            return (phrase.left, hasMark ? phrase.right : rewrite)
        }
        if let lineBreak = rewrite.firstIndex(where: \.isNewline) {
            return around(phrase: phrase, marks: String(rewrite[..<lineBreak]), lineBreak: String(rewrite[lineBreak...]))
        }

        var (left, right) = phrase
        if endsSentence(rewrite), !endsSentence(left), !endsSentence(right) { right = rewrite }
        guard let firstSpace = rewrite.firstIndex(where: \.isWhitespace),
              let lastSpace = rewrite.lastIndex(where: \.isWhitespace) else {
            return (left, right)
        }
        let closing = rewrite[..<firstSpace].filter { !plainMarks.contains($0) }
        let opening = rewrite[lastSpace...].dropFirst().filter { !plainMarks.contains($0) }
        if !closing.isEmpty, !left.contains(closing) { left = closing + left }
        if !opening.isEmpty, !right.contains(opening) { right += opening }
        return (left, right)
    }

    /// Puts the line break of the rewrite on the side where the dictated phrase stops.
    private static func around(
        phrase: (left: String, right: String),
        marks: String,
        lineBreak: String
    ) -> (left: String, right: String) {
        let breaksLeft = phrase.left.contains(where: \.isNewline)
        let breaksRight = phrase.right.contains(where: \.isNewline)
        let opensNextLine = !breaksRight && (breaksLeft || endsSentence(phrase.left) && !endsSentence(phrase.right))
        if opensNextLine { return (marks + lineBreak, phrase.right) }
        let phraseMarks = phrase.right.prefix { !$0.isNewline }.trimmingCharacters(in: .whitespaces)
        return (phrase.left, (phraseMarks.isEmpty ? marks : phraseMarks) + lineBreak)
    }

    private static func strength(_ separator: String) -> Int {
        if separator.contains(where: \.isNewline) { return 3 }
        if endsSentence(separator) { return 2 }
        return separator.allSatisfy(\.isWhitespace) ? 0 : 1
    }
}
