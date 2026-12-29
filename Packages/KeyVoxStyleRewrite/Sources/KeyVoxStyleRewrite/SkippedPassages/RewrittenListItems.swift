/// Finds the list markers a rewrite put in front of its words.
struct RewrittenListItems {
    let text: String
    let words: [RepairWordToken]

    /// Whether the word itself is the number of a list item.
    func isNumberMarker(_ index: Int) -> Bool {
        words[index].text.allSatisfy(\.isNumber)
            && NumberEvidenceRunAnalysis.isOrderedListMarker(range: words[index].range, in: text)
    }

    /// The symbol and space in front of the first word of a bulleted item.
    func bullet(before index: Int) -> Substring? {
        guard let line = lineStart(before: index), line.last?.isWhitespace == true,
              line.contains(where: { !$0.isWhitespace }) else {
            return nil
        }
        return line
    }

    /// The text between the start of the line and the word, when no other word comes before it there.
    private func lineStart(before index: Int) -> Substring? {
        let start = index > 0 ? words[index - 1].range.upperBound : text.startIndex
        let gap = text[start..<words[index].range.lowerBound]
        if let newline = gap.lastIndex(where: \.isNewline) { return gap[gap.index(after: newline)...] }
        return index == 0 ? gap : nil
    }
}
