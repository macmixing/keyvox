import Foundation

/// A number said right after an amount can be its cents or something else, as in twenty dollars twelve. The rewrite
/// shows which one the model understood, so this writes it into the dictated text the number repairs compare with.
struct SpokenCentsAgreement {
    private static let cents: ClosedRange<Decimal> = 10...99

    func settled(original: String, rewritten: String) -> String {
        let dictated = MoneyDriftRepair.dictatedNumbers(in: original)
        guard dictated.contains(where: { $0.symbol != nil }) else { return original }

        lazy var written = MoneyDriftRepair.dictatedNumbers(in: rewritten)
        func isWritten(_ value: Decimal) -> Bool { written.contains { $0.values.contains(value) } }

        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for number in dictated {
            guard let cents = number.cents, let price = number.values.first,
                  !isWritten(price), isWritten(price - cents.value / 100), isWritten(cents.value) else { continue }
            edits.append((cents.start..<cents.start, ","))
        }
        for (amount, next) in zip(dictated, dictated.dropFirst()) {
            guard let symbol = amount.symbol, amount.cents == nil, let whole = amount.values.first,
                  next.symbol == nil, let cents = next.values.first, Self.cents.contains(cents),
                  original[amount.range.upperBound..<next.range.lowerBound].allSatisfy(\.isWhitespace),
                  let price = WrittenPrice.all(in: rewritten).first(where: { $0.symbol == symbol && $0.value == whole + cents / 100 }),
                  !isWritten(whole) else { continue }
            edits.append((amount.range.lowerBound..<next.range.upperBound, String(rewritten[price.range])))
        }
        return NumberEvidenceRepairSupport.applying(edits, to: original)
    }
}
