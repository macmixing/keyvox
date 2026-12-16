import Foundation

/// Which sentence periods the boundary head judges.
extension WordSpanTokenizer {
    /// True when the sentence boundary before `index` is an unlocked period (never `?` or `!`) that ends a
    /// sentence, not one that closes an initial or a title.
    func isPeriodBoundary(_ index: Int) -> Bool {
        guard index > 0, words.indices.contains(index),
              let boundary = words[index].boundary, unlocked(boundary) else { return false }
        return text.substring(with: boundary).trimmingCharacters(in: .whitespacesAndNewlines) == "."
            && !isAbbreviated(wordText(index - 1))
    }

    /// An initial, or a title such as the ones English writes without vowels.
    private func isAbbreviated(_ word: String) -> Bool {
        word.count == 1 || (isCapitalized(word) && word.allSatisfy(\.isLetter)
            && !word.lowercased().contains(where: Self.vowels.contains))
    }

    /// The words that follow a period `isPeriodBoundary` accepts.
    func sentencePeriods() -> [Int] {
        words.indices.filter(isPeriodBoundary)
    }

    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]
}
