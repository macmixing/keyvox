import Foundation
import KeyVoxLinguistics

/// A number in a text, in words or digits, with every word that belongs to it.
struct SpokenNumber {
    /// What the number can mean. Empty when its words do not settle on one value.
    private(set) var values: [Decimal]
    /// The digits the words would be written with, which is how unsettled numbers are recognized.
    let digits: String
    fileprivate(set) var symbol: String?
    /// Whether the next word is what is being counted, so the number is not a price said without its currency.
    let countsThings: Bool
    fileprivate(set) var range: Range<String.Index>

    func matches(value: Decimal?, digits otherDigits: String) -> Bool {
        if let value, !values.isEmpty { return values.contains(value) }
        return !digits.isEmpty && digits == otherDigits
    }

    func matches(_ other: SpokenNumber) -> Bool {
        other.values.isEmpty
            ? matches(value: nil, digits: other.digits)
            : other.values.contains { matches(value: $0, digits: other.digits) }
    }

    static func all(in text: String, outside excluded: [Range<String.Index>] = []) -> [SpokenNumber] {
        SpokenNumberScanner(text: text, excluded: excluded).numbers()
    }

    init(
        values: [Decimal],
        digits: String,
        symbol: String?,
        countsThings: Bool = false,
        range: Range<String.Index>
    ) {
        self.values = values
        self.digits = digits
        self.symbol = symbol
        self.countsThings = countsThings
        self.range = range
    }

    fileprivate mutating func share(scale: Decimal) {
        values += values.map { $0 * scale }
    }

    fileprivate mutating func settle(on value: Decimal) {
        values = [value]
    }

    fileprivate mutating func add(cents: SpokenNumber) {
        guard let major = values.first, let minor = cents.values.first else { return }
        values = [major + minor]
        range = range.lowerBound..<cents.range.upperBound
    }
}

private struct SpokenNumberScanner {
    private static let rangeWords: Set<String> = ["to", "or", "and"]
    private static let parts: [String: Decimal] = ["half": 0.5, "quarter": 0.25]
    private static let maximumWordsBeforeCents = 3

    private struct Scanned {
        var number: SpokenNumber
        let tokens: Range<Int>
        let unit: CurrencyUnits.Unit?
        let trailingScale: Decimal?
        var hasCents = false
    }

    let text: String
    private let tokens: [RepairTaggedToken]

    init(text: String, excluded: [Range<String.Index>]) {
        self.text = text
        tokens = RepairTokenization.taggedTokens(in: text).filter { token in
            !excluded.contains { $0.overlaps(token.token.range) }
        }
    }

    func numbers() -> [SpokenNumber] {
        var scanned: [Scanned] = []
        var index = tokens.startIndex
        while index < tokens.endIndex {
            if let price = priceWithCents(from: index) {
                scanned.append(price)
                index = price.tokens.upperBound
                continue
            }
            guard isNumber(index) else {
                index += 1
                continue
            }
            let number = scan(from: index)
            index = number.tokens.upperBound
            if let last = scanned.last {
                if addsCents(number, to: last) {
                    scanned[scanned.count - 1].number.add(cents: number.number)
                    scanned[scanned.count - 1].hasCents = true
                    continue
                }
                if let scale = number.trailingScale, joinsRange(last, number) {
                    scanned[scanned.count - 1].number.share(scale: scale)
                }
            }
            scanned.append(number)
        }
        settleShortPrices(in: &scanned)
        return scanned.map(\.number)
    }

    /// Reads an amount and the cents said after its unit as one price. The amount can also be an article.
    private func priceWithCents(from index: Int) -> Scanned? {
        let startsNumber = isNumber(index)
        guard startsNumber || tokens[index].token.normalized == "a" else { return nil }
        let whole = startsNumber ? scan(from: index) : nil
        let unitIndex = whole?.tokens.upperBound ?? index + 1
        guard unitIndex < tokens.endIndex, isSpaced(unitIndex),
              let unit = CurrencyUnits.unit(for: tokens[unitIndex]), unit.scale == .major,
              let amount = whole.map({ $0.number.values.first }) ?? 1,
              let cents = SpokenCents.following(unitIndex, in: tokens, text: text) else {
            return nil
        }
        let value = amount + Decimal(cents.value) / 100
        return Scanned(
            number: SpokenNumber(
                values: [value],
                digits: "\(value)".filter(\.isNumber),
                symbol: unit.symbol,
                range: tokens[index].token.range.lowerBound..<tokens[cents.end - 1].token.range.upperBound
            ),
            tokens: index..<cents.end,
            unit: unit,
            trailingScale: nil,
            hasCents: true
        )
    }

    /// An amount said the short way can mean dollars and cents or hundreds. Another price with cents in the same
    /// sentence settles it.
    private func settleShortPrices(in scanned: inout [Scanned]) {
        for index in scanned.indices
        where scanned[index].number.values.isEmpty && !scanned[index].number.countsThings && !scanned[index].hasCents {
            guard (3...4).contains(scanned[index].number.digits.count), let digits = Decimal(string: scanned[index].number.digits),
                  scanned.contains(where: { $0.hasCents && isSameSentence($0.number.range, scanned[index].number.range) }) else {
                continue
            }
            scanned[index].number.settle(on: digits / 100)
        }
    }

    private func isSameSentence(_ first: Range<String.Index>, _ second: Range<String.Index>) -> Bool {
        let gap = first.lowerBound < second.lowerBound
            ? text[first.upperBound..<second.lowerBound]
            : text[second.upperBound..<first.lowerBound]
        return !SentencePunctuation.endsSentence(in: gap)
    }

    private func scan(from start: Int) -> Scanned {
        var end = start + 1
        var isSettled = true
        while let next = continuation(at: end) {
            if separator(before: end) == ", " { isSettled = false }
            end = next
        }

        let impliesOne = followsArticle(start)
        if isSettled { end = endOfFirstAmount(in: start..<end, impliesOne: impliesOne) }
        let words = mergedDigits(in: start..<end)
        var value = isSettled ? words.flatMap { self.value(of: $0, impliesOne: impliesOne) } : nil
        var digits = value.map { "\($0)".filter(\.isNumber) }
            ?? self.digits(of: tokens[start..<end].map(\.token), impliesOne: impliesOne)

        // A part added after the number, as in two and a half, changes a value that is not worth guessing unless a
        // scale follows.
        if end + 2 < tokens.endIndex,
           (end...(end + 2)).allSatisfy(isSpaced),
           SpokenCardinal.isConnector(tokens[end].token),
           let part = Self.parts[tokens[end + 2].token.normalized] {
            let scaleIndex = end + 3
            if let whole = value, scaleIndex < tokens.endIndex, isSpaced(scaleIndex),
               let scale = SpokenCardinal.scale(of: tokens[scaleIndex].token.normalized) {
                value = (whole + part) * Decimal(scale)
                digits = value.map { "\($0)" } ?? ""
                end = scaleIndex + 1
            } else {
                value = nil
                digits = ""
            }
        }

        let unit = end < tokens.endIndex && isSpaced(end) ? CurrencyUnits.unit(for: tokens[end]) : nil
        if unit?.scale == .minor { value = value.map { $0 / 100 } }
        let lowerBound = tokens[impliesOne ? start - 1 : start].token.range.lowerBound
        return Scanned(
            number: SpokenNumber(
                values: value.map { [$0] } ?? [],
                digits: digits,
                symbol: unit?.symbol,
                countsThings: unit == nil && countsThings(before: end),
                range: lowerBound..<tokens[unit == nil ? end - 1 : end].token.range.upperBound
            ),
            tokens: start..<end,
            unit: unit,
            trailingScale: trailingScale(of: tokens[start..<end].map(\.token))
        )
    }

    // MARK: Where a number ends

    /// A connector also joins two whole amounts, as in five hundred and two hundred.
    private func endOfFirstAmount(in range: Range<Int>, impliesOne: Bool) -> Int {
        func value(of range: Range<Int>, impliesOne: Bool) -> Decimal? {
            mergedDigits(in: range).flatMap { self.value(of: $0, impliesOne: impliesOne) }
        }
        guard value(of: range, impliesOne: impliesOne) == nil else { return range.upperBound }
        return range.last { index in
            SpokenCardinal.isConnector(tokens[index].token)
                && value(of: range.lowerBound..<index, impliesOne: impliesOne) != nil
                && value(of: index + 1..<range.upperBound, impliesOne: false) != nil
        } ?? range.upperBound
    }

    /// The index after the next word of the number, or nil when the number ends before `index`.
    private func continuation(at index: Int) -> Int? {
        guard index < tokens.endIndex else { return nil }
        let previous = tokens[index - 1].token
        let separator = separator(before: index)
        let isSpace = separator.allSatisfy(\.isWhitespace)

        if isNumber(index) {
            let joinsDigits = isDigits(index - 1) && isDigits(index)
            if isSpace { return index + 1 }
            if joinsDigits {
                return separator == "." || separator == ":" || isDigitGroup(index) ? index + 1 : nil
            }
            return separator == "-" || (separator == ", " && SpokenCardinal.isScale(previous)) ? index + 1 : nil
        }

        let joinsParts = RepairNumberParsing.isSpellOutDecimalSeparator(tokens[index].token)
            || (SpokenCardinal.isConnector(tokens[index].token) && SpokenCardinal.isScale(previous))
        guard isSpace, joinsParts, index + 1 < tokens.endIndex, isNumber(index + 1), isSpaced(index + 1) else {
            return nil
        }
        return index + 2
    }

    private func isNumber(_ index: Int) -> Bool {
        isDigits(index) || RepairNumberParsing.canStartSpellOutIntegerParsing(tokens[index].token.text)
    }

    private func isDigits(_ index: Int) -> Bool {
        tokens[index].token.text.allSatisfy(\.isNumber)
    }

    private func isDigitGroup(_ index: Int) -> Bool {
        separator(before: index) == "," && tokens[index].token.text.count == 3
    }

    private func separator(before index: Int) -> Substring {
        text[tokens[index - 1].token.range.upperBound..<tokens[index].token.range.lowerBound]
    }

    private func isSpaced(_ index: Int) -> Bool {
        separator(before: index).allSatisfy { $0.isWhitespace || $0 == "-" }
    }

    // MARK: What a number means

    /// Joins digits split by their separators into one word, or returns nil when they are not one number.
    private func mergedDigits(in range: Range<Int>) -> [String]? {
        var words: [String] = []
        for index in range {
            let word = tokens[index].token.normalized
            guard index > range.lowerBound, isDigits(index), isDigits(index - 1) else {
                words.append(word)
                continue
            }
            if isDigitGroup(index) {
                words[words.count - 1] += word
            } else if separator(before: index) == ".", !words[words.count - 1].contains(".") {
                words[words.count - 1] += "." + word
            } else {
                return nil
            }
        }
        return words
    }

    private func value(of words: [String], impliesOne: Bool) -> Decimal? {
        if words.count == 1, let value = RepairNumberParsing.parsedSpellOutInteger(words[0]) { return Decimal(value) }

        let wordsBeforeScale = words.prefix { SpokenCardinal.scale(of: $0) == nil }
        let scales = words.dropFirst(wordsBeforeScale.count).map(SpokenCardinal.scale(of:))
        if let decimal = decimal(of: Array(wordsBeforeScale)), scales.allSatisfy({ $0 != nil }) {
            return scales.reduce(decimal) { $0 * Decimal($1 ?? 1) }
        }
        return SpokenCardinal.value(ofWords: words, impliesOne: impliesOne).map { Decimal($0) }
    }

    private func decimal(of words: [String]) -> Decimal? {
        if words.count == 1, words[0].allSatisfy({ $0.isNumber || $0 == "." }) { return Decimal(string: words[0]) }

        guard let point = words.firstIndex(where: RepairNumberParsing.isSpellOutDecimalSeparator(word:)),
              let whole = SpokenCardinal.value(ofWords: Array(words[..<point]), impliesOne: false) else {
            return nil
        }
        let fraction = digits(ofWords: Array(words[(point + 1)...]), impliesOne: false)
        return fraction.isEmpty ? nil : Decimal(string: "\(whole).\(fraction)")
    }

    private func digits(of tokens: [RepairWordToken], impliesOne: Bool) -> String {
        digits(ofWords: tokens.map(\.normalized), impliesOne: impliesOne)
    }

    /// Reads as many whole numbers as the words hold, in order. Empty when a word belongs to none of them.
    private func digits(ofWords words: [String], impliesOne: Bool) -> String {
        var digits = ""
        var index = words.startIndex
        while index < words.endIndex {
            if words[index].allSatisfy(\.isNumber) {
                digits += words[index]
                index += 1
                continue
            }
            if words[index] == "oh" || RepairNumberParsing.parsedSpellOutInteger(words[index]) == 0 {
                digits += "0"
                index += 1
                continue
            }
            let ends = stride(from: words.endIndex, to: index, by: -1)
            guard let end = ends.first(where: {
                SpokenCardinal.value(ofWords: Array(words[index..<$0]), impliesOne: impliesOne && index == 0) != nil
            }), let value = SpokenCardinal.value(ofWords: Array(words[index..<end]), impliesOne: impliesOne && index == 0) else {
                return ""
            }
            digits += String(value)
            index = end
        }
        return digits
    }

    private func trailingScale(of tokens: [RepairWordToken]) -> Decimal? {
        let scales = tokens.reversed().prefix(while: SpokenCardinal.isScale)
        return scales.isEmpty ? nil : scales.reduce(1) { $0 * Decimal(SpokenCardinal.scale(of: $1.normalized) ?? 1) }
    }

    // MARK: What surrounds a number

    /// Whether the article before a number stands for one. After half or of it is part of a fraction instead.
    private func followsArticle(_ index: Int) -> Bool {
        guard SpokenCardinal.isScale(tokens[index].token),
              index > tokens.startIndex,
              tokens[index - 1].token.normalized == "a",
              isSpaced(index) else {
            return false
        }
        return index < 2 || !["half", "of"].contains(tokens[index - 2].token.normalized)
    }

    private func countsThings(before index: Int) -> Bool {
        guard index < tokens.endIndex, isSpaced(index) else { return false }
        switch tokens[index].tag {
        case .noun, .adjective, .classifier, .otherWord, nil: return true
        default: return false
        }
    }

    private func addsCents(_ cents: Scanned, to price: Scanned) -> Bool {
        guard price.unit?.scale == .major,
              cents.unit?.scale == .minor,
              cents.unit?.symbol == price.unit?.symbol,
              let cent = cents.number.values.first, cent < 1 else {
            return false
        }
        let words = tokens[(price.tokens.upperBound + 1)..<cents.tokens.lowerBound]
        return (1...Self.maximumWordsBeforeCents).contains(words.count) && words.first?.tag == .conjunction
    }

    private func joinsRange(_ low: Scanned, _ high: Scanned) -> Bool {
        let words = tokens[low.tokens.upperBound..<high.tokens.lowerBound].map(\.token.normalized)
        return low.unit == nil && low.trailingScale == nil
            && (words.isEmpty || (words.count == 1 && Self.rangeWords.contains(words[0])))
    }
}
