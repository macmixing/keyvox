import Foundation

/// Reads number words as one whole number. The formatter only accepts tens and ones as one joined word, while a
/// dictation can have them apart.
enum SpokenWholeNumber {
    static func value(of words: some Sequence<String>) -> Int? {
        var text = ""
        var awaitsOnes = false
        for word in words {
            let value = RepairNumberParsing.canStartSpellOutIntegerParsing(word) ? RepairNumberParsing.parsedSpellOutInteger(word) : nil
            if !text.isEmpty { text += awaitsOnes && value.map((1...9).contains) == true ? "-" : " " }
            text += word
            awaitsOnes = value.map { (20...90).contains($0) && $0.isMultiple(of: 10) } == true
        }
        return RepairNumberParsing.parsedSpellOutNumberPhrase(text) ?? RepairNumberParsing.parsedSpellOutInteger(text)
    }
}
