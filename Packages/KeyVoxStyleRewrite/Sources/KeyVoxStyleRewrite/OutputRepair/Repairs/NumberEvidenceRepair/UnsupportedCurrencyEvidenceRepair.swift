import Foundation

/// Checks every amount that has a currency nobody dictated. It keeps the currency when the words near it are about
/// money, with the dictated amount, and loses it otherwise.
struct UnsupportedCurrencyEvidenceRepair {
    func repair(original: String, rewritten: String) -> String {
        let numbers = MoneyDriftRepair.dictatedNumbers(in: rewritten)
        guard numbers.contains(where: { $0.symbol != nil }) else { return rewritten }

        let dictated = DictatedMoney(text: original)
        let pairs = NumberAlignment(dictated: dictated.numbers, rewritten: numbers).pairs
        let prices = WrittenPrice.all(in: rewritten)
        let edits = zip(numbers, pairs).compactMap { number, pair -> NumberEvidenceRepairSupport.Edit? in
            guard let symbol = number.symbol, !symbol.allSatisfy(\.isLetter) else { return nil }
            let plain = Self.withoutCurrency(rewritten[number.range], symbol: symbol)
            let rest = rewritten[number.range.upperBound...]
            let ending = rest.prefix(while: \.isLetter)
            if !ending.isEmpty, RepairNumberParsing.parsedOrdinalInteger(plain + ending) != nil {
                return (number.range, plain)
            }
            guard let pair, !Self.continues(rest),
                  dictated.areSaidTogether(pair.dictated) else {
                return nil
            }
            let price = prices.first { $0.range == number.range }
            let replacement: String?
            if pair.isSameAmount, dictated.leavesOutScale(pair.dictated.lowerBound) {
                replacement = dictated.text(of: pair.dictated)
            } else if dictated.isMoney(pair.dictated.lowerBound) {
                replacement = pair.isSameAmount ? nil : price.flatMap { dictated.prices(for: pair.dictated, like: $0) }
            } else {
                let addsPoint = dictated.numbers[pair.dictated.lowerBound].values.isEmpty && plain.contains(".")
                replacement = pair.isSameAmount && !addsPoint ? plain : dictated.text(of: pair.dictated)
            }
            return replacement.map { (number.range, $0) }
        }
        return NumberEvidenceRepairSupport.applying(edits, to: rewritten)
    }

    /// Whether the number is only the start of what is written there.
    private static func continues(_ rest: Substring) -> Bool {
        rest.first?.isLetter == true || rest.first == "." && rest.dropFirst().first?.isNumber == true
    }

    private static func withoutCurrency(_ price: Substring, symbol: String) -> String {
        if let range = price.range(of: symbol, options: .caseInsensitive) {
            return price.replacingCharacters(in: range, with: "").trimmingCharacters(in: .whitespaces)
        }
        guard let unit = RepairTokenization.wordTokens(in: String(price)).last else { return String(price) }
        return String(String(price)[..<unit.range.lowerBound]).trimmingCharacters(in: .whitespaces)
    }
}

private extension DictatedMoney {
    func text(of range: ClosedRange<Int>) -> String {
        String(text[numbers[range.lowerBound].range.lowerBound..<numbers[range.upperBound].range.upperBound])
    }

    /// The dictated words with a price for each number, or nil when one of the numbers can mean several amounts or
    /// was already dictated as money. A rewrite that adds a scale said with another amount is right too.
    func prices(for range: ClosedRange<Int>, like price: WrittenPrice) -> String? {
        var result = ""
        var end = numbers[range.lowerBound].range.lowerBound
        for number in numbers[range] {
            guard number.symbol == nil, number.values.count == 1, let value = number.values.first,
                  !SpokenCardinal.isScale(price.value / max(value, 1)),
                  let amount = MoneyDriftRepair.formatted(
                      value, like: price, isGrouped: text[number.range].contains(",")
                  ) else {
                return nil
            }
            result += text[end..<number.range.lowerBound] + amount
            end = number.range.upperBound
        }
        return result
    }
}
