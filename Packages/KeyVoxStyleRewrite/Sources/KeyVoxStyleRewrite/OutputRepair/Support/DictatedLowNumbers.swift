import Foundation

/// Tells whether a digit in the rewrite stands for a number that was dictated on its own as a word.
final class DictatedLowNumbers {
    private let original: String
    private let rewrittenTokens: [RepairWordToken]
    private lazy var originalTokens = RepairTokenization.wordTokens(in: original)
    private lazy var originalIndices = Dictionary(
        uniqueKeysWithValues: RepairMatching.matchOriginalTokens(originalTokens, to: rewrittenTokens).map { ($0.value, $0.key) }
    )

    init(original: String, rewrittenTokens: [RepairWordToken]) {
        self.original = original
        self.rewrittenTokens = rewrittenTokens
    }

    func saysWord(_ word: String, for value: Int, at index: Int) -> Bool {
        // The dictation already had the digit, for example as a list number.
        if originalIndices[index] != nil { return false }

        let start = (0..<index).reversed().lazy.compactMap { self.originalIndices[$0] }.first.map { $0 + 1 } ?? 0
        let end = (index + 1..<rewrittenTokens.count).lazy.compactMap { self.originalIndices[$0] }.first ?? originalTokens.count
        guard start < end else { return true }

        let spoken = Array(originalTokens[start..<end])
        if let position = spoken.firstIndex(where: { $0.normalized == word }) {
            // Next to a spoken zero the word is one digit of a longer number.
            return !zip(spoken, spoken.dropFirst()).enumerated().contains { offset, pair in
                (offset == position && NumberEvidenceRunAnalysis.isDroppedZeroPlaceholderCandidate(pair.1)
                    || offset + 1 == position && NumberEvidenceRunAnalysis.isDroppedZeroPlaceholderCandidate(pair.0))
                    && RepairNumberParsing.isNumberRunSeparator(between: pair.0, and: pair.1, in: original)
            }
        }
        return !spoken.contains { RepairNumberParsing.parsedOrdinalInteger($0.text) == value }
    }
}
