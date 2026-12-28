import Foundation

/// Writes the currency that was dictated with an amount when the rewrite shows another one.
struct DictatedCurrencyRepair {
    func repair(original: String, rewritten: String) -> String {
        let dictated = DictatedMoney(text: original)
        let currencies = dictated.numbers.indices.map(dictated.sharedCurrency)
        guard currencies.contains(where: { $0 != nil }) else { return rewritten }

        let shown = DictatedMoney(text: rewritten)
        let prices = WrittenPrice.all(in: rewritten)
        let pairs = NumberAlignment(dictated: dictated.numbers, rewritten: shown.numbers).pairs
        var written: [(price: WrittenPrice, currency: DictatedCurrency?, canShare: Bool)] = []
        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for (index, pair) in pairs.enumerated() {
            // Cents said with a word of their own are a number of their own.
            let said = pair.map { currencies[$0.dictated].compactMap(\.self) } ?? []
            let currency = said.first.flatMap { first in said.allSatisfy(first.isSame) ? first : nil }
            if let price = prices.first(where: { $0.range == shown.numbers[index].range }) {
                // A currency that is said but not clear is still another one.
                written.append((price, currency, pair.map { !$0.dictated.contains(where: dictated.hasCurrency) } ?? true))
            } else if let currency, let other = shown.currency(of: index), !currency.isSame(as: other) {
                edits += Self.edits(replacing: other, with: currency, at: shown.numbers[index].range, in: rewritten)
            }
        }

        // An amount said without a currency has the one of the amounts around it, unless they show several.
        var replacements: [String: DictatedCurrency] = [:]
        var unclearSymbols: Set<String> = []
        for (price, currency, _) in written {
            guard let currency else { continue }
            if currency.isWritten(as: price.symbol, country: price.country(in: rewritten)) {
                unclearSymbols.insert(price.symbol)
            } else if let other = replacements.updateValue(currency, forKey: price.symbol), !currency.isSame(as: other) {
                unclearSymbols.insert(price.symbol)
            }
        }
        edits += written.flatMap { price, currency, canShare -> [NumberEvidenceRepairSupport.Edit] in
            let isRight = currency?.isWritten(as: price.symbol, country: price.country(in: rewritten))
            let shared = !canShare || unclearSymbols.contains(price.symbol) ? nil : replacements[price.symbol]
            guard isRight != true, let currency = currency ?? shared else { return [] }
            return Self.edits(writing: currency, on: price, in: rewritten)
        }
        return NumberEvidenceRepairSupport.applying(edits, to: rewritten)
    }

    private static func edits(writing currency: DictatedCurrency, on price: WrittenPrice, in text: String) -> [NumberEvidenceRepairSupport.Edit] {
        let figure = text[price.range].dropFirst(price.symbol.count).drop(while: \.isWhitespace)
        let symbol = price.rangeWithCountry(in: text).lowerBound..<figure.startIndex
        if let word = currency.word, isBeside(word.text, symbol.lowerBound..<price.range.upperBound, in: text) { return [(symbol, "")] }
        if let sign = currency.sign { return [(symbol, sign)] }
        guard let word = currency.word else { return [] }
        if currency.isBefore { return [(symbol, word.text + " ")] }
        return [(symbol, ""), (price.range.upperBound..<price.range.upperBound, " " + word.text)]
    }

    private static func isBeside(_ word: String, _ range: Range<String.Index>, in text: String) -> Bool {
        let pattern = "(?<!\\p{L})\(NSRegularExpression.escapedPattern(for: word))(?!\\p{L})"
        return text[..<range.lowerBound].range(of: pattern + "\\s*$", options: [.regularExpression, .caseInsensitive]) != nil
            || text[range.upperBound...].range(of: "^\\s*" + pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Writes one name or code of a currency in the place of another, on the side of the amount it was said on.
    private static func edits(
        replacing other: DictatedCurrency,
        with currency: DictatedCurrency,
        at number: Range<String.Index>,
        in text: String
    ) -> [NumberEvidenceRepairSupport.Edit] {
        guard let word = currency.word, let otherWord = other.word else { return [] }
        guard currency.isBefore != other.isBefore else { return [(otherWord.range, word.text)] }
        if other.isBefore {
            return [(otherWord.range.lowerBound..<number.lowerBound, ""), (number.upperBound..<number.upperBound, " " + word.text)]
        }
        let figure = text[number.lowerBound..<otherWord.range.lowerBound].trimmingCharacters(in: .whitespaces)
        return [(number.lowerBound..<otherWord.range.upperBound, word.text + " " + figure)]
    }
}
