import Foundation

/// What the words of one number mean, as a value or as the digits they would be written with.
enum SpokenNumberValue {
    static func value(of words: [String], impliesOne: Bool) -> Decimal? {
        if words.count == 1, let value = SpokenFraction.value(ofDigits: words[0]) { return value }
        if words.count == 1, let value = RepairNumberParsing.parsedSpellOutInteger(words[0]) { return Decimal(value) }

        let wordsBeforeScale = words.prefix { SpokenCardinal.scale(of: $0) == nil }
        let scales = words.dropFirst(wordsBeforeScale.count).map(SpokenCardinal.scale(of:))
        if let decimal = decimal(of: Array(wordsBeforeScale)), scales.allSatisfy({ $0 != nil }) {
            return scales.reduce(decimal) { $0 * Decimal($1 ?? 1) }
        }
        return SpokenCardinal.value(ofWords: words, impliesOne: impliesOne).map { Decimal($0) }
    }

    private static func decimal(of words: [String]) -> Decimal? {
        if words.count == 1, words[0].allSatisfy({ $0.isNumber || $0 == "." }) { return Decimal(string: words[0]) }

        guard let point = words.firstIndex(where: RepairNumberParsing.isSpellOutDecimalSeparator(word:)),
              let whole = SpokenCardinal.value(ofWords: Array(words[..<point]), impliesOne: false) else {
            return nil
        }
        let fraction = digits(of: Array(words[(point + 1)...]), impliesOne: false)
        return fraction.isEmpty ? nil : Decimal(string: "\(whole).\(fraction)")
    }

    /// Reads as many whole numbers as the words hold, in order. Empty when a word belongs to none of them.
    static func digits(of words: [String], impliesOne: Bool) -> String {
        var digits = ""
        var index = words.startIndex
        while index < words.endIndex {
            if words[index].allSatisfy(\.isNumber) {
                digits += words[index]
                index += 1
                continue
            }
            if words[index] == "oh" || RepairNumberParsing.parsedSpellOutInteger(words[index]) == 0 {
                digits += "0"
                index += 1
                continue
            }
            let ends = stride(from: words.endIndex, to: index, by: -1)
            guard let end = ends.first(where: {
                SpokenCardinal.value(ofWords: Array(words[index..<$0]), impliesOne: impliesOne && index == 0) != nil
            }), let value = SpokenCardinal.value(ofWords: Array(words[index..<end]), impliesOne: impliesOne && index == 0) else {
                return ""
            }
            digits += String(value)
            index = end
        }
        return digits
    }
}
