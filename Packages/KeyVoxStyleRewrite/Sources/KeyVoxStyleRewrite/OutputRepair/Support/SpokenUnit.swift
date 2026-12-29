import Foundation
import KeyVoxLinguistics

/// The currency said right behind an amount, with every word that belongs to it.
struct SpokenUnit {
    private static let maximumCountryWords = 2

    let unit: CurrencyUnits.Unit
    let tokens: Range<Int>
    /// Whether the name of a country comes first, so the sign alone does not say which currency it is.
    let hasCountry: Bool

    init?(at index: Int, in tokens: [RepairTaggedToken], isSpaced: (Int) -> Bool) {
        guard index < tokens.endIndex, isSpaced(index) else { return nil }
        if CurrencyUnits.isCode(tokens[index].token.text) {
            unit = CurrencyUnits.Unit(symbol: CurrencyUnits.sign(of: tokens[index].token.text, isNarrow: true), scale: .major)
            self.tokens = index..<index + 1
            hasCountry = false
            return
        }

        var name = index
        while name < index + Self.maximumCountryWords, CurrencyUnits.unit(for: tokens[name]) == nil,
              Self.canNameCountry(tokens[name]), name + 1 < tokens.endIndex, isSpaced(name + 1) {
            name += 1
        }
        guard let named = CurrencyUnits.unit(for: tokens[name]), name == index || named.scale == .major else { return nil }
        hasCountry = name > index
        // The smaller unit behind the name of its currency is the one that is meant.
        if named.scale == .major, name + 1 < tokens.endIndex, isSpaced(name + 1),
           CurrencyUnits.unit(for: tokens[name + 1])?.scale == .minor {
            unit = CurrencyUnits.Unit(symbol: named.symbol, scale: .minor)
            self.tokens = index..<name + 2
        } else {
            unit = named
            self.tokens = index..<name + 1
        }
    }

    private static func canNameCountry(_ word: RepairTaggedToken) -> Bool {
        word.token.text.first?.isUppercase == true && word.tag != .determiner
            && !RepairNumberParsing.canStartSpellOutIntegerParsing(word.token.text)
    }
}
