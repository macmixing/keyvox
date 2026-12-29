import Foundation

/// Finds a number that is still in the other text, only on the other side of a word next to it. A rewrite can write an
/// amount behind its currency code, or in front of it.
enum MovedNumber {
    /// - Parameters:
    ///   - words: The words in `tokens` that stand for the ones around the number.
    ///   - taken: The words of `tokens` that already have their match.
    static func isBeside(_ words: [Int], _ number: some Sequence<RepairWordToken>, in tokens: [RepairWordToken], taken: Set<Int>) -> Bool {
        let digits = digits(of: number.map(\.text))
        let isFree = { (index: Int) in
            tokens.indices.contains(index) && !taken.contains(index) && RepairNumberParsing.numericValue(for: tokens[index]) != nil
        }
        return digits != nil && words.contains { word in
            let after = ((word + 1)...).prefix(while: isFree)
            let before = stride(from: word - 1, through: 0, by: -1).prefix(while: isFree).reversed()
            return digits == self.digits(of: after.map { tokens[$0].text }) || digits == self.digits(of: before.map { tokens[$0].text })
        }
    }

    private static func digits(of words: [String]) -> String? {
        guard !words.isEmpty else { return nil }
        return words.allSatisfy { $0.allSatisfy(\.isNumber) } ? words.joined() : SpokenWholeNumber.value(of: words).map(String.init)
    }
}
