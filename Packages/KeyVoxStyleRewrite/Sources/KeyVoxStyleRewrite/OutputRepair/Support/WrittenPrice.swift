import Foundation

/// A price written with a currency symbol, including any magnitude that follows its digits.
struct WrittenPrice {
    let symbol: String
    let value: Decimal
    /// The digits as written, or empty when a magnitude means they are not the whole price.
    let digits: String
    let isGrouped: Bool
    let range: Range<String.Index>

    private static let magnitudeLetters: [String: Int] = ["k": 1_000, "m": 1_000_000, "b": 1_000_000_000]

    private static let regex = try? NSRegularExpression(
        // A symbol made of letters does not start in the middle of a word or a currency code.
        pattern: "(?<!\\p{L}(?=\\p{L}))(\(CurrencyUnits.symbolPattern))\\s*(\\d{1,3}(?:,\\d{3})+|\\d+|(?=\\.\\d))(\\.\\d+|\(SpokenFraction.characterPattern))?(?!\\d|,\\d)"
            + "(?:(\(magnitudeLetters.keys.sorted().joined(separator: "|")))(?!\\p{L})"
            + "|[\\s-]+(\(SpokenCardinal.scalePattern))(?!\\p{L}))?",
        options: [.caseInsensitive]
    )

    /// The letters of a country in front of a currency symbol.
    private static let maximumCountryLetters = 3

    /// The letters of a country in front of the symbol, as in US$ or CA$.
    func country(in text: String) -> Substring {
        text[Self.countryStart(before: range.lowerBound, in: text)..<range.lowerBound]
    }

    func rangeWithCountry(in text: String) -> Range<String.Index> {
        Self.countryStart(before: range.lowerBound, in: text)..<range.upperBound
    }

    static func countryStart(before symbol: String.Index, in text: String) -> String.Index {
        let country = text[..<symbol].reversed().prefix(while: \.isLetter)
        guard country.count <= maximumCountryLetters, country.allSatisfy(\.isUppercase) else { return symbol }
        return text.index(symbol, offsetBy: -country.count)
    }

    static func all(in text: String) -> [WrittenPrice] {
        let matches = regex?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
        return matches.compactMap { match in
            func group(_ index: Int) -> String? {
                Range(match.range(at: index), in: text).map { String(text[$0]) }
            }
            guard let range = Range(match.range, in: text),
                  let symbol = group(1),
                  CurrencyUnits.symbols.contains(symbol),
                  let whole = group(2) else {
                return nil
            }
            let number = whole.replacingOccurrences(of: ",", with: "") + (group(3) ?? "")
            guard let amount = SpokenFraction.value(ofDigits: number) ?? Decimal(string: number) else { return nil }
            let magnitude = group(4).flatMap { magnitudeLetters[$0.lowercased()] }
                ?? group(5).flatMap { SpokenCardinal.scale(of: $0.lowercased()) }
            return WrittenPrice(
                symbol: symbol,
                value: amount * Decimal(magnitude ?? 1),
                digits: magnitude == nil ? number.filter(\.isNumber) : "",
                isGrouped: whole.contains(","),
                range: range
            )
        }
    }
}
