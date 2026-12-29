import Foundation

/// Replaces a price the model got wrong. A price that was dictated is never replaced, so every number the rewrite
/// still shows is first matched with the dictated number it stands for, and only what is left over can be wrong.
struct MoneyDriftRepair {
    func repair(original: String, rewritten: String) -> String {
        var prices = WrittenPrice.all(in: rewritten)
        guard !prices.isEmpty else { return rewritten }

        var dictated = Self.dictatedNumbers(in: original)
        guard dictated.contains(where: { $0.symbol != nil }) else { return rewritten }
        if Self.losesCents(of: dictated, in: prices) {
            for index in dictated.indices { dictated[index].settleOnCents() }
        }

        for number in SpokenNumber.all(in: rewritten, outside: prices.map(\.range)) {
            let matches = dictated.indices.filter { dictated[$0].matches(number) }
            if let index = matches.first(where: { (dictated[$0].symbol == nil) == (number.symbol == nil) }) ?? matches.first {
                dictated.remove(at: index)
            }
        }
        removeDictatedPrices(from: &prices, matching: &dictated)

        guard !prices.isEmpty, dictated.allSatisfy({ !$0.values.isEmpty }) else { return rewritten }
        let candidates = dictated.filter { !$0.countsThings }
        let sources = candidates.count == prices.count ? candidates : candidates.filter { $0.symbol != nil }
        guard sources.count == prices.count,
              zip(sources, prices).allSatisfy({ $0.symbol == nil || $0.symbol == $1.symbol }) else {
            return rewritten
        }

        var repaired = rewritten
        for (source, price) in zip(sources, prices).reversed() {
            guard let value = source.values.first, let text = Self.formatted(value, like: price) else { continue }
            repaired.replaceSubrange(price.range, with: text)
        }
        return repaired
    }

    /// Every number of a text in order, with the written prices among them.
    static func dictatedNumbers(in text: String) -> [SpokenNumber] {
        let prices = WrittenPrice.all(in: text)
        return (SpokenNumber.all(in: text, outside: prices.map(\.range)) + prices.map(SpokenNumber.init(price:)))
            .sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// Whether the rewrite shows a dictated price without its point. It then has no say in what a price said the
    /// short way means, since it writes dollars and cents as hundreds.
    private static func losesCents(of dictated: [SpokenNumber], in prices: [WrittenPrice]) -> Bool {
        dictated.contains { number in
            guard number.symbol != nil, number.values.count == 1, let value = number.values.first else { return false }
            return !prices.contains { $0.value == value } && prices.contains { $0.value == value * 100 }
        }
    }

    private func removeDictatedPrices(from prices: inout [WrittenPrice], matching dictated: inout [SpokenNumber]) {
        // Prices usually keep their order, so a price said twice belongs to the place where it was said.
        let inOrder = dictated.indices.filter { !dictated[$0].countsThings }
        if inOrder.count == prices.count {
            for (index, position) in inOrder.enumerated().reversed()
            where dictated[position].matches(value: prices[index].value, digits: prices[index].digits) {
                dictated.remove(at: position)
                prices.remove(at: index)
            }
        }
        for index in prices.indices.reversed() {
            guard let match = dictated.lastIndex(where: {
                $0.matches(value: prices[index].value, digits: prices[index].digits)
            }) else { continue }
            dictated.remove(at: match)
            prices.remove(at: index)
        }
    }

    static func formatted(_ value: Decimal, like price: WrittenPrice, isGrouped: Bool = false) -> String? {
        guard value * 100 < Decimal(Int.max) else { return nil }
        let cents = NSDecimalNumber(decimal: value * 100).intValue
        let whole = cents / 100
        if price.digits.isEmpty, cents % 100 == 0, let text = SpokenMagnitude.text(for: whole) { return price.symbol + text }
        let digits = price.isGrouped || isGrouped ? MoneyFormatting.grouped(whole) : String(whole)
        return price.symbol + digits + (cents % 100 == 0 ? "" : String(format: ".%02d", cents % 100))
    }
}

private extension SpokenNumber {
    init(price: WrittenPrice) {
        self.init(values: [price.value], digits: price.digits, symbol: price.symbol, range: price.range)
    }
}
