import Foundation

/// Joins a dictated price that the model wrote as two, one for the whole amount and one for its cents.
struct SplitPriceRepair {
    func repair(original: String, rewritten: String) -> String {
        let prices = WrittenPrice.all(in: rewritten)
        let pairs = zip(prices, prices.dropFirst()).filter { isJoined($0, to: $1, in: rewritten) }
        guard !pairs.isEmpty else { return rewritten }

        let dictated = MoneyDriftRepair.dictatedNumbers(in: original)
        let edits = pairs.compactMap { whole, cents -> NumberEvidenceRepairSupport.Edit? in
            // An amount that was dictated by itself is not half of another one.
            guard ![whole, cents].contains(where: { price in dictated.contains { $0.values.contains(price.value) } }),
                  let amount = dictated.lazy
                    .filter({ $0.symbol == whole.symbol })
                    .compactMap(\.values.first)
                    .first(where: { isSplit($0, into: whole.value, and: cents.value) }),
                  let text = MoneyDriftRepair.formatted(amount, like: whole) else {
                return nil
            }
            return (whole.range.lowerBound..<cents.range.upperBound, text)
        }
        return NumberEvidenceRepairSupport.applying(edits, to: rewritten)
    }

    private func isJoined(_ whole: WrittenPrice, to cents: WrittenPrice, in text: String) -> Bool {
        guard whole.symbol == cents.symbol else { return false }
        let gap = String(text[whole.range.upperBound..<cents.range.lowerBound])
        let words = RepairTokenization.wordTokens(in: gap)
        guard words.count <= 1, words.allSatisfy(SpokenCardinal.isConnector) else { return false }
        return gap.allSatisfy { $0.isLetter || $0.isWhitespace || $0 == "," }
    }

    /// The cents can stand alone or behind a whole amount the model made up.
    private func isSplit(_ amount: Decimal, into whole: Decimal, and cents: Decimal) -> Bool {
        let part = amount - whole
        guard part > 0, part < 1 else { return false }
        return cents == part * 100 || cents > part && isWhole(cents - part)
    }

    private func isWhole(_ value: Decimal) -> Bool {
        var value = value, rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return rounded == value
    }
}
