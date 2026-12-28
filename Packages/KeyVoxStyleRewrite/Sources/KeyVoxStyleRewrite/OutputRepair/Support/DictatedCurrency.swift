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

    /// - Parameters:
    ///   - number: The tokens of the amount, with its unit when one was said.
    ///   - isSpaced: Whether only a space separates a token from the one before it.
    init?(of number: SpokenNumber, at words: Range<Int>, in tokens: [RepairTaggedToken], isSpaced: (Int) -> Bool) {
        let (previous, next) = (words.lowerBound - 1, words.upperBound)
        for (neighbor, gap) in [(previous, previous + 1), (next, next)]
        where tokens.indices.contains(neighbor) && isSpaced(gap) && CurrencyUnits.isCode(tokens[neighbor].token.text) {
            kind = .code(tokens[neighbor].token.text)
            word = tokens[neighbor].token
            return
        }
        // Every amount without a unit of its own has its symbol from a written price.
        let units = words.filter { CurrencyUnits.unit(for: tokens[$0]) != nil }
        if let index = units.first(where: { CurrencyUnits.unit(for: tokens[$0])?.scale == .major }) ?? units.first,
           let unit = CurrencyUnits.unit(for: tokens[index]) {
            let name = tokens[index].token.normalized
            guard !CurrencyUnits.hasOtherMeaning(name), !CurrencyUnits.isSharedMinorUnit(name) else { return nil }
            kind = .symbol(unit.symbol)
            word = tokens[index].token
        } else if let symbol = number.symbol, !words.contains(where: { tokens[$0].token.normalized == CurrencyUnits.wordForThousand.word }) {
            kind = .symbol(symbol)
            word = nil
        } else {
            return nil
        }
    }

    /// Whether a written symbol, with any country letters in front of it, stands for this currency.
    func isWritten(as symbol: String, country: Substring = "") -> Bool {
        switch kind {
        case let .code(code): Self.sign(of: code, isNarrow: true) == symbol && code.hasPrefix(country)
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

    /// The sign to write in front of an amount, or nil for a currency that is only written as a word.
    var sign: String? {
        let sign = switch kind {
        case let .code(code): Self.sign(of: code, isNarrow: false)
        case let .symbol(symbol): symbol
        }
        return sign.unicodeScalars.contains { $0.properties.generalCategory == .currencySymbol } ? sign : nil
    }

    private static func sign(of code: String, isNarrow: Bool) -> String {
        let style = Decimal.FormatStyle.Currency(code: code, locale: Locale(identifier: "en_US"))
        return Decimal.zero.formatted(style.precision(.fractionLength(0)).presentation(isNarrow ? .narrow : .standard))
            .filter { !$0.isNumber && !$0.isWhitespace }
    }
}
