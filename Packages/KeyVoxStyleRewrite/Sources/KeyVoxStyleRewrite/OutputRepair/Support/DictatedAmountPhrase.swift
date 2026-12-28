import Foundation

/// The dictated words that together say an amount, when only some of them can be read as a number, as in half a
/// million or two and a half. The rewrite has none of the other words, because its number stands for all of them.
struct DictatedAmountPhrase {
    /// The most words in front of a scale that say how many of them there are, as in a quarter of a.
    private static let maximumWordsBefore = 4
    /// The words of a part said after a whole, as in and a half.
    private static let wordsOfPart = 3
    /// How far from its number the rewrite can have a word that is still said there.
    private static let window = 4

    /// Includes the number itself.
    let range: Range<String.Index>
    /// Whether the number is only a part of the amount.
    let hasMoreWords: Bool

    /// - Parameters:
    ///   - number: The tokens of the dictated number.
    ///   - written: The range of the rewritten number that stands for it.
    ///   - isScaled: Whether the rewritten number is the dictated one in hundreds or thousands.
    init(number: Range<Int>, in tokens: [RepairWordToken], text: String, written: Range<String.Index>, rewritten: String, isScaled: Bool) {
        let writtenTokens = RepairTokenization.wordTokens(in: rewritten)
        let before = Set(writtenTokens.prefix { $0.range.upperBound <= written.lowerBound }.suffix(Self.window).map(\.normalized))
        let after = Set(writtenTokens.drop { $0.range.lowerBound < written.upperBound }.prefix(Self.window).map(\.normalized))
        func isSpaced(_ index: Int) -> Bool {
            index > tokens.startIndex && index < tokens.endIndex
                && text[tokens[index - 1].range.upperBound..<tokens[index].range.lowerBound].allSatisfy { $0 == " " || $0 == "-" }
        }

        var (lower, upper) = (number.lowerBound, number.upperBound)
        // A scale alone is how many of them the words before it say.
        if SpokenCardinal.isScale(tokens[lower]) {
            while number.lowerBound - lower < Self.maximumWordsBefore, isSpaced(lower), !before.contains(tokens[lower - 1].normalized) {
                lower -= 1
            }
        }
        // A part of a whole, or a scale that cannot be read.
        if isSpaced(upper), !after.contains(tokens[upper].normalized) {
            if SpokenCardinal.isConnector(tokens[upper]) {
                var end = upper + 1
                while end - number.upperBound < Self.wordsOfPart, isSpaced(end), !after.contains(tokens[end].normalized) { end += 1 }
                if end - number.upperBound == Self.wordsOfPart { upper = end }
            } else if isScaled || SpokenFraction.isPart(tokens[upper]) {
                upper += 1
            }
        }
        // A point in front of the digits belongs to them.
        let start = tokens[lower].range.lowerBound
        let hasPoint = text[..<start].last == "." && text[..<start].dropLast().last?.isWhitespace != false
        range = (hasPoint ? text.index(before: start) : start)..<tokens[upper - 1].range.upperBound
        hasMoreWords = lower < number.lowerBound || upper > number.upperBound
    }
}
