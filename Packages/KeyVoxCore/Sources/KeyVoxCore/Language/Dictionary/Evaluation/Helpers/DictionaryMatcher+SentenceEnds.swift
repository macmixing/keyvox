import Foundation
import KeyVoxPronunciation

extension DictionaryMatcher {
    private static let longestAbbreviation = 4
    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]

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

    /// Initials and titles are followed by a period too. A title is short and written without a vowel,
    /// or the lexicon lists it without phonemes. A short name is neither.
    private func isAbbreviation(_ token: Token) -> Bool {
        let word = token.normalized
        if word.count == 1 { return true }
        guard word.count <= Self.longestAbbreviation, !lexicon.isCommonWord(word) else { return false }
        if !word.contains(where: Self.vowels.contains) { return true }
        return lexicon.pronunciation(for: word).map { !$0.contains(PronunciationLexicon.phonemeSeparator) } ?? false
    }

    private func containsSentenceMark(_ text: String) -> Bool {
        text.range(of: #"[.?!…]["'”’)\]]*\s"#, options: .regularExpression) != nil
    }
}
