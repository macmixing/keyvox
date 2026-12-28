import Foundation

/// The currency said with an amount, by its name, its code, or its sign.
struct DictatedCurrency {
    private enum Kind {
        case code(String)
        case symbol(String)
    }

    private let kind: Kind
    /// The name or code as it was said, or nil when the text already has a sign.
    let word: RepairWordToken?
    /// Whether it was said before the amount.
    let isBefore: Bool
    private let hasCountry: Bool

    /// - Parameters:
    ///   - number: The tokens of the amount, with its unit when one was said.
    ///   - isSpaced: Whether only a space separates a token from the one before it.
    init?(of number: SpokenNumber, at words: Range<Int>, in tokens: [RepairTaggedToken], text: String, isSpaced: (Int) -> Bool) {
        // Every amount without a unit of its own has its symbol from a written price.
        let units = words.compactMap { SpokenUnit(at: $0, in: tokens, isSpaced: isSpaced) }
        let previous = words.lowerBound - 1
        if let unit = units.first(where: { $0.unit.scale == .major }) ?? units.first {
            let (first, last) = (tokens[unit.tokens.lowerBound].token, tokens[unit.tokens.upperBound - 1].token)
            guard unit.hasCountry
                || !CurrencyUnits.hasOtherMeaning(first.normalized) && !CurrencyUnits.isSharedMinorUnit(first.normalized) else {
                return nil
            }
            let range = first.range.lowerBound..<last.range.upperBound
            kind = CurrencyUnits.isCode(first.text) ? .code(first.text) : .symbol(unit.unit.symbol)
            word = RepairWordToken(text: String(text[range]), normalized: text[range].lowercased(), range: range)
            isBefore = false
            hasCountry = unit.hasCountry
        } else if previous >= 0, isSpaced(words.lowerBound), CurrencyUnits.isCode(tokens[previous].token.text) {
            kind = .code(tokens[previous].token.text)
            word = tokens[previous].token
            isBefore = true
            hasCountry = false
        } else if let symbol = number.symbol, !words.contains(where: { tokens[$0].token.normalized == CurrencyUnits.wordForThousand.word }) {
            kind = .symbol(symbol)
            word = nil
            isBefore = false
            hasCountry = false
        } else {
            return nil
        }
    }

    /// Whether a written symbol, with any country letters in front of it, stands for this currency.
    func isWritten(as symbol: String, country: Substring = "") -> Bool {
        switch kind {
        case let .code(code): CurrencyUnits.sign(of: code, isNarrow: true) == symbol && code.hasPrefix(country)
        case let .symbol(own): own == symbol
        }
    }

    func isSame(as other: DictatedCurrency) -> Bool {
        switch (kind, other.kind) {
        case let (.code(code), .code(otherCode)): code == otherCode
        case let (_, .symbol(symbol)): isWritten(as: symbol)
        case let (.symbol(symbol), .code): other.isWritten(as: symbol)
        }
    }

    /// The sign to write in front of an amount, or nil for a currency that is only written in words.
    var sign: String? {
        guard !hasCountry else { return nil }
        let sign = switch kind {
        case let .code(code): CurrencyUnits.sign(of: code, isNarrow: false)
        case let .symbol(symbol): symbol
        }
        return sign.unicodeScalars.contains { $0.properties.generalCategory == .currencySymbol } ? sign : nil
    }
}
