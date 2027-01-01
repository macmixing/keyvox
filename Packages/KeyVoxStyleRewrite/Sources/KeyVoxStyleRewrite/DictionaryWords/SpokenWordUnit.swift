import Foundation

/// Words that were said as one thing: a dictionary entry, a number, or any single word.
struct SpokenWordUnit {
    /// The letters and digits, the same for every way to write these words. A number is always in digits.
    let key: String
    let tokens: Range<Int>
    /// How many letters follow the entry in its last word, such as a plural.
    var endingLength = 0

    static func saysNumber(_ token: RepairWordToken) -> Bool {
        token.normalized.contains(where: \.isNumber) || RepairNumberParsing.canStartSpellOutIntegerParsing(token.normalized)
    }
}
