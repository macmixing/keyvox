import Foundation

/// Finds the parts of a text in the recording's own text, which has other spaces and capitals.
struct RecordedTextAlignment {
    /// The UTF-8 offsets of each character of the recording's text that is not a space.
    private let recorded: [Range<Int>]
    /// Which of those characters each UTF-16 offset of the text begins, and which one ends there.
    private var characterStartingAt: [Int: Int] = [:]
    private var characterEndingAt: [Int: Int] = [:]

    /// Nil unless the recording's text has all the characters of `text`, and none but spaces between them.
    init?(text: String, recordedText: String) {
        var recorded: [Range<Int>] = []
        var recordedCharacters: [Character] = []
        var offset = 0
        for character in recordedText {
            let end = offset + character.utf8.count
            if !character.isWhitespace {
                recorded.append(offset..<end)
                recordedCharacters.append(character)
            }
            offset = end
        }
        self.recorded = recorded

        var position = 0
        offset = 0
        for character in text {
            let end = offset + character.utf16.count
            if !character.isWhitespace {
                guard position < recorded.count,
                      character == recordedCharacters[position]
                        || character.lowercased() == recordedCharacters[position].lowercased() else { return nil }
                characterStartingAt[offset] = position
                characterEndingAt[end] = position
                position += 1
            }
            offset = end
        }
    }

    /// The UTF-8 offsets in the recording's text of a range of the text that starts and ends with a word.
    func recordedRange(of range: NSRange) -> Range<Int>? {
        guard let first = characterStartingAt[range.location],
              let last = characterEndingAt[range.location + range.length], first <= last else { return nil }
        return recorded[first].lowerBound..<recorded[last].upperBound
    }
}
