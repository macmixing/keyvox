import Foundation
import KeyVoxLinguistics

/// A number in a text, in words or digits, with every word that belongs to it.
struct SpokenNumber {
    /// What the number can mean. Empty when its words do not settle on one value.
    private(set) var values: [Decimal]
    /// The digits the words would be written with, which is how unsettled numbers are recognized.
    let digits: String
    fileprivate(set) var symbol: String?
    /// The cents said after the unit of the amount, and where they start.
    fileprivate(set) var cents: (value: Decimal, start: String.Index)?
    /// Whether the next word is what is being counted, so the number is not a price said without its currency.
    let countsThings: Bool
    private var isShortPrice = false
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

    /// Reads digits said the short way, as in four fifty, as dollars and cents or as hundreds.
    fileprivate mutating func readShortPrice(_ digits: Decimal) {
        values = [digits / 100, digits]
        isShortPrice = true
    }

    /// Leaves only dollars and cents as the meaning of a price said the short way.
    mutating func settleOnCents() {
        if isShortPrice { values = Array(values.prefix(1)) }
    }

    fileprivate mutating func add(cents: SpokenNumber) {
        guard let major = values.first, let minor = cents.values.first else { return }
        values = [major + minor]
        range = range.lowerBound..<cents.range.upperBound
    }
}

private struct SpokenNumberScanner {
    private static let rangeWords: Set<String> = ["to", "or", "and"]
    private static let maximumWordsBeforeCents = 3

    private struct Scanned {
        var number: SpokenNumber
        let tokens: Range<Int>
        let unit: SpokenUnit?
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
              CurrencyUnits.unit(for: tokens[unitIndex])?.scale == .major,
              let unit = SpokenUnit(at: unitIndex, in: tokens, isSpaced: isSpaced),
              let amount = whole.map({ $0.number.values.first }) ?? 1,
              let cents = SpokenCents.following(unitIndex, in: tokens, text: text) else {
            return nil
        }
        let value = amount + Decimal(cents.value) / 100
        var number = SpokenNumber(
            values: [value],
            digits: "\(value)".filter(\.isNumber),
            symbol: unit.unit.symbol,
            range: tokens[index].token.range.lowerBound..<tokens[cents.end - 1].token.range.upperBound
        )
        number.cents = (Decimal(cents.value), tokens[unitIndex].token.range.upperBound)
        return Scanned(
            number: number,
            tokens: index..<cents.end,
            unit: unit,
            trailingScale: nil,
            hasCents: true
        )
    }

    /// An amount said the short way can mean dollars and cents or hundreds. Another price with cents in the same
    /// sentence makes cents more likely.
    private func settleShortPrices(in scanned: inout [Scanned]) {
        for index in scanned.indices
        where scanned[index].number.values.isEmpty && !scanned[index].number.countsThings && !scanned[index].hasCents {
            guard (3...4).contains(scanned[index].number.digits.count), let digits = Decimal(string: scanned[index].number.digits),
                  scanned.contains(where: { $0.hasCents && isSameSentence($0.number.range, scanned[index].number.range) }) else {
                continue
            }
            scanned[index].number.readShortPrice(digits)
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
        var value = isSettled ? words.flatMap { SpokenNumberValue.value(of: $0, impliesOne: impliesOne) } : nil
        var digits = value.map { "\($0)".filter(\.isNumber) }
            ?? SpokenNumberValue.digits(of: tokens[start..<end].map(\.token.normalized), impliesOne: impliesOne)

        // A part added after the number, as in two and a half, changes a value that is not worth guessing unless a
        // scale follows.
        if end + 2 < tokens.endIndex,
           (end...(end + 2)).allSatisfy(isSpaced),
           SpokenCardinal.isConnector(tokens[end].token),
           let count = tokens[end + 1].token.normalized == "a" ? 1 : RepairNumberParsing.numericValue(for: tokens[end + 1].token),
           SpokenFraction.isPart(tokens[end + 2].token) {
            let scaleIndex = end + 3
            if let whole = value, let part = SpokenFraction.value(of: tokens[end + 2].token), scaleIndex < tokens.endIndex, isSpaced(scaleIndex),
               let scale = SpokenCardinal.scale(of: tokens[scaleIndex].token.normalized) {
                value = (whole + Decimal(count) * part) * Decimal(scale)
                digits = value.map { "\($0)" } ?? ""
                end = scaleIndex + 1
            } else {
                value = nil
                digits = ""
            }
        }

        // Digits that go on in a word that is not a number are only the start of an amount.
        if continuesUnread(end) {
            value = nil
            digits = ""
        }

        if let value, isSaidInThousands(end) { return inThousands(value, tokens: start..<end) }

        let unit = SpokenUnit(at: end, in: tokens, isSpaced: isSpaced)
        if unit?.unit.scale == .minor { value = value.map { $0 / 100 } }
        let lowerBound = startsWithPoint(start)
            ? text.index(before: tokens[start].token.range.lowerBound)
            : tokens[impliesOne ? start - 1 : start].token.range.lowerBound
        return Scanned(
            number: SpokenNumber(
                values: value.map { [$0] } ?? [],
                digits: digits,
                symbol: unit?.unit.symbol,
                countsThings: unit == nil && countsThings(before: end),
                range: lowerBound..<tokens[(unit?.tokens.upperBound ?? end) - 1].token.range.upperBound
            ),
            tokens: start..<end,
            unit: unit,
            trailingScale: trailingScale(of: tokens[start..<end].map(\.token))
        )
    }

    /// Whether the word at `index` says that the amount before it is thousands of money.
    private func isSaidInThousands(_ index: Int) -> Bool {
        guard index < tokens.endIndex, isSpaced(index),
              tokens[index].token.normalized == CurrencyUnits.wordForThousand.word else {
            return false
        }
        return index + 1 == tokens.endIndex || !isSpaced(index + 1) || tokens[index + 1].tag != .noun
    }

    /// The figure alone is a right reading too, for a rewrite that keeps the word behind it.
    private func inThousands(_ value: Decimal, tokens range: Range<Int>) -> Scanned {
        let thousand = CurrencyUnits.wordForThousand
        let end = range.upperBound + 1
        return Scanned(
            number: SpokenNumber(
                values: [value * thousand.value, value],
                digits: "\(value)".filter(\.isNumber),
                symbol: thousand.symbol,
                range: tokens[range.lowerBound].token.range.lowerBound..<tokens[end - 1].token.range.upperBound
            ),
            tokens: range.lowerBound..<end,
            unit: nil,
            trailingScale: nil
        )
    }

    // MARK: Where a number ends

    /// A connector also joins two whole amounts, as in five hundred and two hundred.
    private func endOfFirstAmount(in range: Range<Int>, impliesOne: Bool) -> Int {
        func value(of range: Range<Int>, impliesOne: Bool) -> Decimal? {
            mergedDigits(in: range).flatMap { SpokenNumberValue.value(of: $0, impliesOne: impliesOne) }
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

    /// Whether the digits are only the part after a point, as in .5.
    private func startsWithPoint(_ index: Int) -> Bool {
        let before = text[..<tokens[index].token.range.lowerBound]
        guard isDigits(index), before.last == "." else { return false }
        return before.dropLast().last.map { !$0.isNumber && !$0.isLetter } ?? true
    }

    private func continuesUnread(_ index: Int) -> Bool {
        guard index < tokens.endIndex, isDigits(index - 1), !isNumber(index) else { return false }
        return [".", ","].contains(separator(before: index)) && tokens[index].token.text.first?.isNumber == true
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
                words.append(startsWithPoint(index) ? "0." + word : word)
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
        guard let major = price.unit, major.unit.scale == .major,
              let minor = cents.unit, minor.unit.scale == .minor,
              minor.unit.symbol == major.unit.symbol
                || CurrencyUnits.isCode(tokens[major.tokens.lowerBound].token.text)
                && CurrencyUnits.isSharedMinorUnit(tokens[minor.tokens.lowerBound].token.normalized),
              let cent = cents.number.values.first, cent < 1 else {
            return false
        }
        let words = tokens[major.tokens.upperBound..<cents.tokens.lowerBound]
        return (1...Self.maximumWordsBeforeCents).contains(words.count) && words.first?.tag == .conjunction
    }

    private func joinsRange(_ low: Scanned, _ high: Scanned) -> Bool {
        let words = tokens[low.tokens.upperBound..<high.tokens.lowerBound].map(\.token.normalized)
        return low.unit == nil && low.trailingScale == nil
            && (words.isEmpty || (words.count == 1 && Self.rangeWords.contains(words[0])))
    }
}
