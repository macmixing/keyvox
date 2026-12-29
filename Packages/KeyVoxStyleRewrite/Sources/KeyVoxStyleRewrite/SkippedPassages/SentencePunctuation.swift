enum SentencePunctuation {
    static func isTerminator(_ character: Character) -> Bool {
        character == "." || character == "!" || character == "?" || character == "…"
    }

    static func isSentenceMark(_ character: Character) -> Bool {
        isTerminator(character) || character == "," || character == ";" || character == ":"
    }

    static func endsSentence(in gap: Substring) -> Bool {
        gap.contains { isTerminator($0) || $0.isNewline }
    }

    static func hasTerminatorAfterLastWord(_ text: String) -> Bool {
        text.reversed().prefix { !$0.isLetter && !$0.isNumber }.contains(where: isTerminator)
    }

    static func removingTrailingMarks(from text: String) -> String {
        var text = text
        while let last = text.last, isSentenceMark(last) || last.isWhitespace {
            text.removeLast()
        }
        return text
    }
}
