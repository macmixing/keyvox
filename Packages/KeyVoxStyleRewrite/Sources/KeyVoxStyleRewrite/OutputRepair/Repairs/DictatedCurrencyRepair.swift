import Foundation

/// Writes the currency that was dictated with an amount when the rewrite shows another one.
struct DictatedCurrencyRepair {
    func repair(original: String, rewritten: String) -> String {
        let dictated = DictatedMoney(text: original)
        let currencies = dictated.numbers.indices.map(dictated.currency)
        guard currencies.contains(where: { $0 != nil }) else { return rewritten }

        let shown = DictatedMoney(text: rewritten)
        let prices = WrittenPrice.all(in: rewritten)
        let pairs = NumberAlignment(dictated: dictated.numbers, rewritten: shown.numbers).pairs
        var written: [(price: WrittenPrice, currency: DictatedCurrency?)] = []
        var edits: [NumberEvidenceRepairSupport.Edit] = []
        for (index, pair) in pairs.enumerated() {
            // Cents said with a word of their own are a number of their own.
            let said = pair.map { currencies[$0.dictated].compactMap(\.self) } ?? []
            let currency = said.count == 1 ? said[0] : nil
            if let price = prices.first(where: { $0.range == shown.numbers[index].range }) {
                written.append((price, currency))
            } else if let currency, let word = currency.word, let other = shown.currency(of: index), let otherWord = other.word,
                      !currency.isSame(as: other) {
                edits.append((otherWord.range, word.text))
            }
        }

        // An amount said without a currency has the one of the amounts around it, unless they show several.
        var replacements: [String: DictatedCurrency] = [:]
        var unclearSymbols: Set<String> = []
        for (price, currency) in written {
            guard let currency else { continue }
            if currency.isWritten(as: price.symbol, country: price.country(in: rewritten)) {
                unclearSymbols.insert(price.symbol)
            } else if let other = replacements.updateValue(currency, forKey: price.symbol), !currency.isSame(as: other) {
                unclearSymbols.insert(price.symbol)
            }
        }
        edits += written.flatMap { price, currency -> [NumberEvidenceRepairSupport.Edit] in
            let isRight = currency?.isWritten(as: price.symbol, country: price.country(in: rewritten))
            let shared = unclearSymbols.contains(price.symbol) ? nil : replacements[price.symbol]
            guard isRight != true, let currency = currency ?? shared else { return [] }
            return Self.edits(writing: currency, on: price, in: rewritten)
        }
        return NumberEvidenceRepairSupport.applying(edits, to: rewritten)
    }

    private static func edits(writing currency: DictatedCurrency, on price: WrittenPrice, in text: String) -> [NumberEvidenceRepairSupport.Edit] {
        let figure = text[price.range].dropFirst(price.symbol.count).drop(while: \.isWhitespace)
        let symbol = price.rangeWithCountry(in: text).lowerBound..<figure.startIndex
        let next = text[price.range.upperBound...].drop(while: \.isWhitespace).prefix(while: \.isLetter)
        if let word = currency.word, next.caseInsensitiveCompare(word.text) == .orderedSame { return [(symbol, "")] }
        if let sign = currency.sign { return [(symbol, sign)] }
        guard let word = currency.word else { return [] }
        return [(symbol, ""), (price.range.upperBound..<price.range.upperBound, " " + word.text)]
    }
}
