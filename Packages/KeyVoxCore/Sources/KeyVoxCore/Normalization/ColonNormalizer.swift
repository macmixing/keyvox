import KeyVoxLinguistics
import Foundation

/// Writes a spoken colon, or a word the transcriber heard in its place, as a colon, replacing
/// whatever punctuation the transcriber put on either side of it. The word stays a word when it is
/// part of a hyphenated word or one of the user's dictionary entries, belongs to a listed phrase
/// that names the body part, or follows a word that needs a noun after it, unless the written word
/// follows a phrase that introduces examples and does not run straight into a conjunction or
/// preposition, and when nothing comes before it in the dictation. The written word also stays a word when it opens a sentence and runs
/// straight into a noun or verb it belongs to. A misheard spelling, such as "Colin", also stays a name when it addresses a
/// person after a phrase that opens with a greeting, farewell, or thanks, or sits next to a
/// spoken punctuation mark, which the speaker would not say beside a spoken colon.
public struct ColonNormalizer {
    private struct WordToken {
        let text: String
        let range: Range<String.Index>
        let role: LexicalRole?
    }

    private static let namePhrases = try? PunctuationNamePhrases()
    private static let greetingPhrases = try? GreetingPhrases()
    private static let examplePhrases = try? ExamplePhrases()
    private static let writtenName = "colon"
    private static let entryMatchingOptions: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    private static let collapsedWhitespaceRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"[^\S\r\n]{2,}"#,
        options: []
    )

    public init() {}

    public func normalize(in text: String, dictionaryEntries: [DictionaryEntry] = []) -> String {
        guard !text.isEmpty else { return text }

        let words = wordTokens(in: text)
        let candidates = words.indices.filter {
            isColonHomophone(words[$0].text) && !isHyphenated(words[$0].range, in: text)
        }
        guard !candidates.isEmpty else { return text }

        let entries = entriesContaining(candidates.map { words[$0].range }, of: text, in: dictionaryEntries)
        let replacements = candidates.reversed().compactMap { index -> (word: Range<String.Index>, span: Range<String.Index>)? in
            spokenColonRange(at: index, words: words, text: text, dictionaryEntries: entries)
                .map { (words[index].range, $0) }
        }
        guard !replacements.isEmpty else { return text }

        let mutable = NSMutableString(string: text)
        var replacedFrom = text.endIndex
        for replacement in replacements where replacement.span.upperBound <= replacedFrom {
            // The line breaks the transcriber put around the spoken colon still start the next line,
            // taking those after it when it has breaks on both sides.
            let breaksAfter = text[replacement.word.upperBound..<replacement.span.upperBound].filter(\.isNewline)
            let breaksBefore = text[replacement.span.lowerBound..<replacement.word.lowerBound].filter(\.isNewline)
            let lineBreaks = breaksAfter.isEmpty ? breaksBefore : breaksAfter
            let separator = replacement.span.upperBound == text.endIndex
                ? ""
                : (lineBreaks.isEmpty ? " " : String(lineBreaks))
            mutable.replaceCharacters(in: NSRange(replacement.span, in: text), with: ":" + separator)
            replacedFrom = replacement.span.lowerBound
        }
        let normalized = mutable as String

        guard let collapsedWhitespaceRegex = Self.collapsedWhitespaceRegex else {
            return stripTerminalPunctuationForShortStandaloneAssociation(in: normalized)
        }
        let collapsed = collapsedWhitespaceRegex.stringByReplacingMatches(
            in: normalized,
            options: [],
            range: NSRange(location: 0, length: (normalized as NSString).length),
            withTemplate: " "
        )
        return stripTerminalPunctuationForShortStandaloneAssociation(in: collapsed)
    }

    /// The span a written colon replaces when the word at `index`, which sounds like one and stands
    /// apart from any hyphen, is a spoken colon.
    private func spokenColonRange(
        at index: Int,
        words: [WordToken],
        text: String,
        dictionaryEntries: [DictionaryEntry]
    ) -> Range<String.Index>? {
        guard isSpokenColon(at: index, words: words, text: text, dictionaryEntries: dictionaryEntries) else {
            return nil
        }
        let word = words[index].range
        let replacement = replacementRange(for: word, in: text)
        // Words must come before the colon in the dictation, and it either ends the dictation,
        // introducing what the speaker sends next, or has words after it.
        guard text[..<replacement.lowerBound].contains(where: isContent),
              replacement.upperBound == text.endIndex || text[replacement.upperBound...].contains(where: isContent) else {
            return nil
        }
        // The written word opening a sentence and running straight into a noun or verb belongs to
        // that sentence's subject, as in "Colon health matters" or "Colon is part of the gut".
        if isWrittenName(words[index].text),
           text[replacement.lowerBound..<word.lowerBound].contains(where: isSentenceBoundary),
           index + 1 < words.endIndex,
           isAdjacent(words[index], words[index + 1], in: text),
           words[index + 1].role == .noun || words[index + 1].role == .verb {
            return nil
        }
        return replacement
    }

    private func isSpokenColon(
        at index: Int,
        words: [WordToken],
        text: String,
        dictionaryEntries: [DictionaryEntry]
    ) -> Bool {
        let word = words[index]
        guard !isInsideDictionaryEntry(word.range, in: text, dictionaryEntries: dictionaryEntries),
              Self.namePhrases?.phraseRange(around: word.range, named: Self.writtenName, in: text) == nil else {
            return false
        }
        if !isWrittenName(word.text),
           addressesPerson(replacementRange(for: word.range, in: text), in: text)
            || neighborsSpokenCommand(at: index, words: words, text: text) {
            return false
        }

        // A phrase that introduces examples leads into what the colon introduces, as in "things
        // like colon", rather than needing the word itself after it. A misheard spelling there
        // stays a name, as in "friends like Colin".
        if isWrittenName(word.text),
           Self.examplePhrases?.endsWithPhrase(text[..<word.range.lowerBound]) == true,
           !joinsFollowingWord(at: index, words: words, text: text) {
            return true
        }

        if index > words.startIndex {
            let previousIndex = words.index(before: index)
            if isAdjacent(words[previousIndex], words[index], in: text) {
                // A word that needs a noun after it would be left without one, as in "the colon"
                // or "between colon".
                switch words[previousIndex].role {
                case .determiner, .preposition:
                    return false
                default:
                    break
                }
            }
        }

        return true
    }

    /// Whether the word whose replaced span is `span` is a name spoken to someone after a phrase
    /// that opens with a greeting, farewell, or thanks, as in "thank you so much for the help,
    /// Colin", "okay, goodbye, Colin", or "good morning. Colin", where the phrase runs back from the
    /// punctuation before the word to the comma before it or the start of its sentence.
    private func addressesPerson(_ span: Range<String.Index>, in text: String) -> Bool {
        guard let greetingPhrases = Self.greetingPhrases else { return false }
        var phraseStart = span.lowerBound
        while phraseStart > text.startIndex {
            let previous = text[text.index(before: phraseStart)]
            if isSentenceBoundary(previous) || previous == "," { break }
            phraseStart = text.index(before: phraseStart)
        }
        return greetingPhrases.startsWithPhrase(text[phraseStart..<span.lowerBound])
    }

    /// Whether a spoken punctuation mark comes right before or right after the word at `index`,
    /// whatever punctuation the transcriber put between them, as in "Colin comma" or "period Colin",
    /// and is not an ordinary word inside a listed phrase, as in "trial period".
    private func neighborsSpokenCommand(at index: Int, words: [WordToken], text: String) -> Bool {
        let lowercased = words.map { $0.text.lowercased() }
        return SpokenCommand.all.contains { command in
            let after = index + 1
            let before = index - command.count
            let candidates = [after, before].filter { start in
                start >= 0 && start + command.count <= lowercased.count && start != index
                    && Array(lowercased[start..<(start + command.count)]) == command
            }
            return candidates.contains { start in
                let markRange = words[start].range.lowerBound..<words[start + command.count - 1].range.upperBound
                return Self.namePhrases?.phraseRange(
                    around: markRange,
                    named: command.joined(separator: " "),
                    in: text
                ) == nil
            }
        }
    }

    /// Whether the word at `index` runs straight into a conjunction or preposition that joins it to
    /// the rest of the sentence, as in "colon and liver" or "colon in the box", so it is the example
    /// itself rather than a mark introducing one.
    private func joinsFollowingWord(at index: Int, words: [WordToken], text: String) -> Bool {
        let next = index + 1
        guard next < words.endIndex, isAdjacent(words[index], words[next], in: text) else { return false }
        return words[next].role == .conjunction || words[next].role == .preposition
    }

    /// Whether the word is spelled as the mark's written name rather than a misheard spelling.
    private func isWrittenName(_ word: String) -> Bool {
        word.lowercased() == Self.writtenName
    }

    private func isAdjacent(_ first: WordToken, _ second: WordToken, in text: String) -> Bool {
        text[first.range.upperBound..<second.range.lowerBound].allSatisfy(\.isWhitespace)
    }

    /// Whether the word is joined to another by a hyphen, as in "semi-colon", so it is part of
    /// that compound word.
    private func isHyphenated(_ range: Range<String.Index>, in text: String) -> Bool {
        (range.lowerBound > text.startIndex && text[text.index(before: range.lowerBound)] == "-")
            || (range.upperBound < text.endIndex && text[range.upperBound] == "-")
    }

    /// The dictionary entries with one of the words at `ranges` anywhere in them. Only these can be
    /// written around one of the words, so the text is not searched for the rest of the dictionary.
    private func entriesContaining(
        _ ranges: [Range<String.Index>],
        of text: String,
        in dictionaryEntries: [DictionaryEntry]
    ) -> [DictionaryEntry] {
        let words = Set(ranges.map { String(text[wholeCharacters(around: $0, in: text)]) })
        return dictionaryEntries.filter { entry in
            words.contains { entry.phrase.range(of: $0, options: Self.entryMatchingOptions) != nil }
        }
    }

    /// The range widened to the whole characters it touches. A search only finds whole characters, and
    /// an invisible joiner or mark beside a word can make the word start or end inside one.
    private func wholeCharacters(around range: Range<String.Index>, in text: String) -> Range<String.Index> {
        let start = text.index(before: text.index(after: range.lowerBound))
        let end = text.index(after: text.unicodeScalars.index(before: range.upperBound))
        return start..<end
    }

    /// Whether the word is part of one of the user's dictionary entries as written in `text`,
    /// wherever it falls in the entry, as in "Kristen Colon".
    private func isInsideDictionaryEntry(
        _ range: Range<String.Index>,
        in text: String,
        dictionaryEntries: [DictionaryEntry]
    ) -> Bool {
        for entry in dictionaryEntries {
            let phrase = entry.phrase.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !phrase.isEmpty else { continue }

            var searchStart = text.startIndex
            while let match = text.range(
                of: phrase,
                options: Self.entryMatchingOptions,
                range: searchStart..<text.endIndex
            ) {
                if match.lowerBound <= range.lowerBound,
                   match.upperBound >= range.upperBound,
                   isWordBoundary(before: match.lowerBound, in: text),
                   isWordBoundary(after: match.upperBound, in: text) {
                    return true
                }
                guard match.lowerBound < range.lowerBound else { break }
                searchStart = text.index(after: match.lowerBound)
            }
        }
        return false
    }

    private func isWordBoundary(before index: String.Index, in text: String) -> Bool {
        guard index > text.startIndex else { return true }
        return !isWordCharacter(text[text.index(before: index)])
    }

    private func isWordBoundary(after index: String.Index, in text: String) -> Bool {
        guard index < text.endIndex else { return true }
        return !isWordCharacter(text[index])
    }

    private func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    private func isContent(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    /// The spoken colon with the spaces, line breaks, and sentence or clause punctuation the
    /// transcriber put on either side of it, which the written colon replaces.
    private func replacementRange(for range: Range<String.Index>, in text: String) -> Range<String.Index> {
        var start = range.lowerBound
        while start > text.startIndex, isSeparator(text[text.index(before: start)]) {
            start = text.index(before: start)
        }

        var end = range.upperBound
        while end < text.endIndex, isSeparator(text[end]) {
            end = text.index(after: end)
        }
        return start..<end
    }

    /// Whether the character is a space, a line break, or punctuation that Unicode marks as ending
    /// a sentence or clause.
    private func isSeparator(_ character: Character) -> Bool {
        character.isWhitespace
            || character.unicodeScalars.allSatisfy { $0.properties.isTerminalPunctuation }
    }

    private func isSentenceBoundary(_ character: Character) -> Bool {
        character == "." || character == "!" || character == "?" || character.isNewline
    }

    private func stripTerminalPunctuationForShortStandaloneAssociation(in text: String) -> String {
        guard !text.contains("\n") else { return text }
        guard text.filter({ $0 == ":" }).count == 1 else { return text }
        guard let colonIndex = text.firstIndex(of: ":") else { return text }

        let lhs = text[..<colonIndex].trimmingCharacters(in: .whitespacesAndNewlines)
        let rhs = text[text.index(after: colonIndex)...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lhs.isEmpty, !rhs.isEmpty else { return text }

        let rhsWithoutTerminalPunctuation = rhs.replacingOccurrences(
            of: #"[.!?…]+["'”’\)\]\}]*\s*$"#,
            with: "",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rhsWithoutTerminalPunctuation.isEmpty else { return text }

        let lhsWords = lhs.split(whereSeparator: \.isWhitespace).count
        let rhsWords = rhsWithoutTerminalPunctuation.split(whereSeparator: \.isWhitespace).count
        guard (1...4).contains(lhsWords), (1...5).contains(rhsWords) else { return text }

        return text.replacingOccurrences(
            of: #"[.!?…]+(["'”’\)\]\}]*\s*)$"#,
            with: "$1",
            options: .regularExpression
        )
    }

    private func wordTokens(in text: String) -> [WordToken] {
        TextLinguistics.analyze(text, features: [.roles, .wordBoundaries]).tokens.compactMap { token in
            guard let range = Range(token.range, in: text) else { return nil }
            return WordToken(text: String(text[range]), range: range, role: token.role)
        }
    }

    private func isColonHomophone(_ token: String) -> Bool {
        let letters = token.lowercased().unicodeScalars.filter { CharacterSet.letters.contains($0) }
        let simplified = String(String.UnicodeScalarView(letters))
        guard simplified.hasPrefix("col"), simplified.hasSuffix("n") else { return false }
        // A mishearing keeps the name's length, as in "Colin", so a longer name such as "Colton" is
        // not one.
        guard simplified.count == Self.writtenName.count else { return false }
        return levenshteinDistance(between: simplified, and: "colon") <= 1
    }

    private func levenshteinDistance(between lhs: String, and rhs: String) -> Int {
        if lhs == rhs { return 0 }
        if lhs.isEmpty { return rhs.count }
        if rhs.isEmpty { return lhs.count }

        let lhsChars = Array(lhs)
        let rhsChars = Array(rhs)
        var previous = Array(0...rhsChars.count)
        var current = Array(repeating: 0, count: rhsChars.count + 1)

        for (i, lhsChar) in lhsChars.enumerated() {
            current[0] = i + 1
            for (j, rhsChar) in rhsChars.enumerated() {
                let substitutionCost = lhsChar == rhsChar ? 0 : 1
                current[j + 1] = min(
                    previous[j + 1] + 1,
                    current[j] + 1,
                    previous[j] + substitutionCost
                )
            }
            swap(&previous, &current)
        }
        return previous[rhsChars.count]
    }
}
