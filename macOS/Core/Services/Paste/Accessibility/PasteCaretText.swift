import Foundation

/// Answers what insertion composition asks of an editor's full text without copying or walking a large document.
/// Offsets are UTF-16 offsets, as Accessibility reports them.
enum PasteCaretText {
    /// Text up to this length is always passed on complete, so only large documents are shortened.
    static let completeTextLength = 1_000

    private static let precedingWordCount = 2
    private static let unitChunkLength = 4_096

    /// The text before the caret. In a large document it starts at an earlier word instead of the beginning.
    ///
    /// Composition looks back past whitespace, punctuation, and invisible characters, but never past two words.
    /// Starting at a word that follows whitespace also keeps every later character boundary where it was.
    static func precedingText(
        in value: String,
        before location: Int,
        completeTextLength: Int = completeTextLength
    ) -> String {
        let offset = min(max(0, location), value.utf16.count)
        guard offset > completeTextLength,
              let caret = characterSafeIndex(in: value, at: offset) else {
            return String(decoding: value.utf16.prefix(offset), as: UTF16.self)
        }

        let text = value[..<caret]
        var start = text.endIndex
        var followingCharacter: Character?
        var wordCount = 0
        var length = 0
        while start > text.startIndex {
            let previous = text.index(before: start)
            let character = text[previous]
            if character.isWhitespace,
               let followingCharacter,
               followingCharacter.isLetter || followingCharacter.isNumber {
                wordCount += 1
                if wordCount >= precedingWordCount, length >= completeTextLength { break }
            }
            followingCharacter = character
            length += character.utf16.count
            start = previous
        }
        return String(text[start...])
    }

    /// The text after the caret. In a large document it ends at a later whitespace instead of the end.
    ///
    /// Composition asks whether a link starts here, and link detection weighs text far beyond the link itself.
    /// The text is therefore only shortened before a plain word, which is never a link.
    static func followingText(
        in value: String,
        after location: Int,
        completeTextLength: Int = completeTextLength
    ) -> String {
        let offset = min(max(0, location), value.utf16.count)
        guard value.utf16.count - offset > completeTextLength,
              let caret = characterSafeIndex(in: value, at: offset) else {
            return String(decoding: value.utf16.dropFirst(offset), as: UTF16.self)
        }

        let text = value[caret...]
        let minimumEnd = value.utf16.index(caret, offsetBy: completeTextLength)
        guard let wordStart = text.firstIndex(where: { $0.isWhitespace == false }),
              let wordEnd = text[wordStart...].firstIndex(where: \.isWhitespace),
              isPlainWord(text[wordStart..<wordEnd]),
              let end = text[max(wordEnd, minimumEnd)...].firstIndex(where: \.isWhitespace) else {
            return String(text)
        }
        return String(text[...end])
    }

    /// Whether `text` ends at the caret and a newline starts there.
    static func isTextBeforeNewline(_ text: String, in value: String, at location: Int) -> Bool {
        guard text.isEmpty == false,
              location >= 0,
              location < value.utf16.count else {
            return false
        }

        let caret = value.utf16.index(value.startIndex, offsetBy: location)
        guard isNewline(value.utf16[caret]) else { return false }

        // A leading line feed may be the second half of a line break, which Swift matches differently for
        // a standalone string than for a slice.
        return text.utf16.first == lineFeed
            ? String(value[..<caret]).hasSuffix(text)
            : value[..<caret].hasSuffix(text)
    }

    /// Whether `value` holds exactly `length` UTF-16 units once its newlines are removed.
    static func hasLength(_ length: Int, withoutNewlinesIn value: String) -> Bool {
        // Newlines are single units that always form their own characters, so units can be counted directly.
        let source = value as NSString
        let expectedNewlineCount = source.length - length
        guard length >= 0, expectedNewlineCount >= 0 else { return false }

        var units = [unichar](repeating: 0, count: min(unitChunkLength, source.length))
        var location = 0
        var newlineCount = 0
        while location < source.length {
            let chunkLength = min(units.count, source.length - location)
            source.getCharacters(&units, range: NSRange(location: location, length: chunkLength))
            for unit in units[..<chunkLength] where isNewline(unit) {
                newlineCount += 1
            }
            location += chunkLength
            if newlineCount > expectedNewlineCount || location - newlineCount > length {
                return false
            }
        }
        return newlineCount == expectedNewlineCount
    }

    /// Letters and numbers, with at most one punctuation mark at the end.
    private static func isPlainWord(_ word: Substring) -> Bool {
        let remainder = word.drop { $0.isLetter || $0.isNumber }
        return remainder.isEmpty || (remainder.count == 1 && remainder.allSatisfy(\.isPunctuation))
    }

    private static let lineFeed: unichar = 0x0A

    /// The members of `CharacterSet.newlines`, compared directly because a whole document can be counted.
    static func isNewline(_ unit: unichar) -> Bool {
        switch unit {
        case 0x0A...0x0D, 0x85, 0x2028, 0x2029:
            return true
        default:
            return false
        }
    }

    /// Nil when the offset splits a surrogate pair, where a slice cannot start or end.
    private static func characterSafeIndex(in value: String, at offset: Int) -> String.Index? {
        value.utf16.index(value.startIndex, offsetBy: offset).samePosition(in: value.unicodeScalars)
    }
}
