import Foundation

/// Checks every amount that has a currency nobody dictated. It keeps the currency when the words near it are about
/// money, with the dictated amount, and loses it otherwise.
struct UnsupportedCurrencyEvidenceRepair {
    /// The letters of a country in front of a currency symbol.
    private static let maximumCountryLetters = 3

    func repair(original: String, rewritten: String) -> String {
        let numbers = MoneyDriftRepair.dictatedNumbers(in: rewritten)
        guard numbers.contains(where: { $0.symbol != nil }) else { return rewritten }

        let dictated = DictatedMoney(text: original)
        let pairs = NumberAlignment(dictated: dictated.numbers, rewritten: numbers).pairs
        let prices = WrittenPrice.all(in: rewritten)
        let edits = zip(numbers, pairs).compactMap { number, pair -> NumberEvidenceRepairSupport.Edit? in
            guard let symbol = number.symbol, !symbol.allSatisfy(\.isLetter) else { return nil }
            let plain = Self.withoutCurrency(rewritten[number.range], symbol: symbol)
            let plainRange = Self.withCountry(number.range, in: rewritten)
            let rest = rewritten[number.range.upperBound...]
            let ending = rest.prefix(while: \.isLetter)
            if !ending.isEmpty, RepairNumberParsing.parsedOrdinalInteger(plain + ending) != nil {
                return (plainRange, plain)
            }
            guard let pair, !Self.continues(rest),
                  dictated.areSaidTogether(pair.dictated) else {
                return nil
            }
            let price = prices.first { $0.range == number.range }
            let isScaled = price.map { dictated.isScaled(pair.dictated, in: $0) } ?? false
            let phrase = dictated.phrase(of: pair.dictated, writtenAt: number.range, in: rewritten, isScaled: isScaled)

            if !(pair.isSameAmount && dictated.leavesOutScale(pair.dictated.lowerBound)),
               dictated.isMoney(pair.dictated.lowerBound) {
                // An amount said with words that are not numbers cannot be read better than the model did.
                guard !pair.isSameAmount, !phrase.hasMoreWords, !isScaled, let price else { return nil }
                return dictated.prices(for: pair.dictated, like: price).map { (number.range, $0) }
            }
            return (plainRange, dictated.keepsFigure(plain, for: pair) && !phrase.hasMoreWords ? plain : String(original[phrase.range]))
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

    private static func withCountry(_ price: Range<String.Index>, in text: String) -> Range<String.Index> {
        let country = text[..<price.lowerBound].reversed().prefix(while: \.isLetter)
        guard country.count <= maximumCountryLetters, country.allSatisfy(\.isUppercase) else { return price }
        return text.index(price.lowerBound, offsetBy: -country.count)..<price.upperBound
    }
}

private extension DictatedMoney {
    /// Whether the rewrite has the dictated number in hundreds or thousands, as when only the scale was not read.
    func isScaled(_ range: ClosedRange<Int>, in price: WrittenPrice) -> Bool {
        guard range.count == 1, let value = numbers[range.lowerBound].values.first else { return false }
        return SpokenCardinal.isScale(price.value / max(value, 1))
    }

    /// Whether the figure of the rewrite says the number the way it was dictated.
    func keepsFigure(_ figure: String, for pair: NumberAlignment.Pair) -> Bool {
        let number = numbers[pair.dictated.lowerBound]
        guard pair.isSameAmount, !(number.values.isEmpty && figure.contains(".")) else { return false }
        // Only a price has its thousands grouped by the model.
        return !text[number.range].allSatisfy(\.isNumber)
    }

    /// The dictated words with a price for each number, or nil when one of the numbers can mean several amounts or
    /// was already dictated as money.
    func prices(for range: ClosedRange<Int>, like price: WrittenPrice) -> String? {
        var result = ""
        var end = numbers[range.lowerBound].range.lowerBound
        for number in numbers[range] {
            guard number.symbol == nil, number.values.count == 1, let value = number.values.first,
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
