/// Splits written words where their capitals and digits split them, as in a brand name.
enum WrittenWordParts {
    enum Kind { case word, capitals, number }

    struct Part {
        let text: Substring
        let kind: Kind
    }

    static let ampersand = "&"

    /// The words of a phrase without accents, and each "&" as a word of its own.
    static func words(in phrase: String) -> [String] {
        var words: [String] = []
        var isInsideWord = false
        for character in phrase {
            let belongs = isWordCharacter(character) || (character == "'" && isInsideWord)
            if belongs, isInsideWord {
                words[words.count - 1].append(character)
            } else if belongs || String(character) == ampersand {
                words.append(String(character))
            }
            isInsideWord = belongs
        }
        return words
    }

    /// The parts of one word: runs of digits, of capitals, and of lowercase letters with the
    /// capital in front of them.
    static func split(_ word: String) -> [Part] {
        var parts: [Part] = []
        var start = word.startIndex
        while start < word.endIndex {
            let first = word[start]
            guard first.isASCII, first.isLetter || first.isNumber else {
                start = word.index(after: start)
                continue
            }
            if first.isNumber {
                let end = word[start...].firstIndex { !($0.isASCII && $0.isNumber) } ?? word.endIndex
                parts.append(Part(text: word[start..<end], kind: .number))
                start = end
                continue
            }
            var end = word[start...].firstIndex { !isCapital($0) } ?? word.endIndex
            let startsLowercase = end < word.endIndex && isLowercase(word[end])
            if startsLowercase, word.distance(from: start, to: end) > 1 {
                // The last capital belongs to the lowercase letters behind it.
                end = word.index(before: end)
            }
            if startsLowercase, word.distance(from: start, to: end) <= 1, isLowercase(word[end]) {
                end = word[end...].firstIndex { !isLowercase($0) && $0 != "'" } ?? word.endIndex
                parts.append(Part(text: word[start..<end], kind: .word))
            } else {
                parts.append(Part(text: word[start..<end], kind: .capitals))
            }
            start = end
        }
        return parts
    }

    private static func isWordCharacter(_ character: Character) -> Bool { character.isLetter || character.isNumber }
    private static func isCapital(_ character: Character) -> Bool { character.isASCII && character.isUppercase }
    private static func isLowercase(_ character: Character) -> Bool { character.isASCII && character.isLowercase }
}
