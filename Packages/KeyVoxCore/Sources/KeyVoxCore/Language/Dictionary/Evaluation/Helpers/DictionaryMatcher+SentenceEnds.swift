import Foundation

extension DictionaryMatcher {
    private static let longestAbbreviation = 4

    /// Whether a replacement would take words from both sides of a sentence end. Words in different
    /// sentences were not said as one name, unless the entry has such a mark inside it too.
    func crossesSentenceEnd(_ proposal: ProposedReplacement, tokens: [Token], text: String) -> Bool {
        guard proposal.tokenEndExclusive - proposal.tokenStart > 1 else { return false }

        let text = text as NSString
        let crosses = (proposal.tokenStart..<(proposal.tokenEndExclusive - 1)).contains {
            isSentenceEnd(after: tokens[$0], before: tokens[$0 + 1], in: text)
        }
        return crosses && !containsSentenceMark(proposal.replacement)
    }

    private func isSentenceEnd(after left: Token, before right: Token, in text: NSString) -> Bool {
        let gapStart = left.range.location + left.range.length
        guard right.range.location > gapStart else { return false }

        let gap = text.substring(with: NSRange(location: gapStart, length: right.range.location - gapStart))
        if gap.contains(where: \.isNewline) { return true }
        guard containsSentenceMark(gap) else { return false }
        return gap.contains("?") || gap.contains("!") || !isAbbreviation(left)
    }

    /// Initials and titles are followed by a period too. They are short, and not everyday words.
    private func isAbbreviation(_ token: Token) -> Bool {
        token.normalized.count == 1
            || (token.normalized.count <= Self.longestAbbreviation && !lexicon.isCommonWord(token.normalized))
    }

    private func containsSentenceMark(_ text: String) -> Bool {
        text.range(of: #"[.?!…]["'”’)\]]*\s"#, options: .regularExpression) != nil
    }
}
