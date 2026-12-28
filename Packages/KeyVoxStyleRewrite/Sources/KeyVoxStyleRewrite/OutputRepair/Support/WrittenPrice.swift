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
        pattern: "(\(CurrencyUnits.symbolPattern))\\s*(\\d{1,3}(?:,\\d{3})+|\\d+|(?=\\.\\d))(\\.\\d+)?(?!\\d|,\\d)"
            + "(?:(\(magnitudeLetters.keys.sorted().joined(separator: "|")))(?!\\p{L})"
            + "|[\\s-]+(\(SpokenCardinal.scalePattern))(?!\\p{L}))?",
        options: [.caseInsensitive]
    )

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
            guard let amount = Decimal(string: number) else { return nil }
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
