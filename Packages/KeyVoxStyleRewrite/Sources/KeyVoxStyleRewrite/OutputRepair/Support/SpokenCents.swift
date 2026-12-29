import Foundation
import KeyVoxLinguistics

/// Cents said right after the whole amount without a unit of their own, as in three dollars fifty.
enum SpokenCents {
    private static let values = 10...99

    /// - Parameter unit: The index of the currency unit the cents follow.
    /// - Returns: The cents and the index after their last word.
    static func following(_ unit: Int, in tokens: [RepairTaggedToken], text: String) -> (value: Int, end: Int)? {
        func isSpaced(_ index: Int) -> Bool {
            index < tokens.count
                && text[tokens[index - 1].token.range.upperBound..<tokens[index].token.range.lowerBound]
                    .allSatisfy { $0 == " " || $0 == "-" }
        }
        var end = unit + 1
        while isSpaced(end), tokens[end].token.text.allSatisfy(\.isNumber) || RepairNumberParsing.canStartSpellOutIntegerParsing(tokens[end].token.text) {
            end += 1
        }
        let words = tokens[(unit + 1)..<max(end, unit + 1)].map(\.token.normalized)
        guard let value = SpokenCardinal.value(ofWords: words, impliesOne: false), values.contains(value) else { return nil }

        // A number in front of a thing counts that thing.
        guard isSpaced(end) else { return (value, end) }
        switch tokens[end].tag {
        case .noun, .adjective, .classifier, .otherWord, nil: return nil
        default: return CurrencyUnits.unit(for: tokens[end]) == nil ? (value, end) : nil
        }
    }
}
