import Foundation

enum CurrencyUnits {
    struct Unit {
        let symbol: String
        let scale: Scale
    }

    enum Scale {
        case major
        case minor
    }

    private static let unitsByLemma: [String: Unit] = [
        "agora": Unit(symbol: "₪", scale: .minor),
        "baht": Unit(symbol: "฿", scale: .major),
        "buck": Unit(symbol: "$", scale: .major),
        "cedi": Unit(symbol: "₵", scale: .major),
        "cent": Unit(symbol: "$", scale: .minor),
        "centavo": Unit(symbol: "$", scale: .minor),
        "centime": Unit(symbol: "Fr", scale: .minor),
        "crown": Unit(symbol: "kr", scale: .major),
        "dinar": Unit(symbol: "د.ك", scale: .major),
        "dirham": Unit(symbol: "د.إ", scale: .major),
        "dong": Unit(symbol: "₫", scale: .major),
        "dollar": Unit(symbol: "$", scale: .major),
        "euro": Unit(symbol: "€", scale: .major),
        "fil": Unit(symbol: "د.ك", scale: .minor),
        "fils": Unit(symbol: "د.ك", scale: .minor),
        "forint": Unit(symbol: "Ft", scale: .major),
        "franc": Unit(symbol: "Fr", scale: .major),
        "grosz": Unit(symbol: "zł", scale: .minor),
        "groszy": Unit(symbol: "zł", scale: .minor),
        "haler": Unit(symbol: "Kč", scale: .minor),
        "hryvnia": Unit(symbol: "₴", scale: .major),
        "kopeck": Unit(symbol: "₽", scale: .minor),
        "kopek": Unit(symbol: "₽", scale: .minor),
        "krona": Unit(symbol: "kr", scale: .major),
        "krone": Unit(symbol: "kr", scale: .major),
        "kroner": Unit(symbol: "kr", scale: .major),
        "kronor": Unit(symbol: "kr", scale: .major),
        "koruna": Unit(symbol: "Kč", scale: .major),
        "lira": Unit(symbol: "₺", scale: .major),
        "naira": Unit(symbol: "₦", scale: .major),
        "paise": Unit(symbol: "₹", scale: .minor),
        "pence": Unit(symbol: "£", scale: .minor),
        "penny": Unit(symbol: "£", scale: .minor),
        "peso": Unit(symbol: "$", scale: .major),
        "pound": Unit(symbol: "£", scale: .major),
        "quid": Unit(symbol: "£", scale: .major),
        "rand": Unit(symbol: "R", scale: .major),
        "real": Unit(symbol: "R$", scale: .major),
        "reais": Unit(symbol: "R$", scale: .major),
        "rial": Unit(symbol: "﷼", scale: .major),
        "riyal": Unit(symbol: "﷼", scale: .major),
        "ruble": Unit(symbol: "₽", scale: .major),
        "rouble": Unit(symbol: "₽", scale: .major),
        "rupee": Unit(symbol: "₹", scale: .major),
        "sen": Unit(symbol: "¥", scale: .minor),
        "shekel": Unit(symbol: "₪", scale: .major),
        "won": Unit(symbol: "₩", scale: .major),
        "yen": Unit(symbol: "¥", scale: .major),
        "yuan": Unit(symbol: "¥", scale: .major),
        "zloty": Unit(symbol: "zł", scale: .major),
    ]

    /// Units whose word is also a weight, a tooth or an everyday word.
    private static let lemmasWithOtherMeanings: Set<String> = ["crown", "pound", "real", "won"]

    static func hasOtherMeaning(_ word: String) -> Bool {
        lemmasWithOtherMeanings.contains(word)
            || word.hasSuffix("s") && lemmasWithOtherMeanings.contains(String(word.dropLast()))
    }

    /// Units below a whole one whose word several currencies share, so it does not tell which one is meant.
    private static let sharedMinorUnits: Set<String> = ["cent", "centavo", "centime", "fil", "fils", "penny", "pennies", "sen"]

    static func isSharedMinorUnit(_ word: String) -> Bool {
        sharedMinorUnits.contains(word) || word.hasSuffix("s") && sharedMinorUnits.contains(String(word.dropLast()))
    }

    static let symbolPattern: String = Array(Set(unitsByLemma.values.map(\.symbol)))
        .sorted { left, right in
            if left.count == right.count {
                return left < right
            }
            return left.count > right.count
        }
        .map { NSRegularExpression.escapedPattern(for: $0) }
        .joined(separator: "|")

    private static let scaledPriceExpression = try? NSRegularExpression(
        pattern: "(?:\(symbolPattern))\\s*\\d[\\d,.]*\(SpokenMagnitude.followingPattern)",
        options: [.caseInsensitive]
    )

    static func hasScaledPrice(_ text: String) -> Bool {
        scaledPriceExpression?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    static let symbols: Set<String> = Set(unitsByLemma.values.map(\.symbol))

    static func unitPattern(for scale: Scale) -> String {
        unitsByLemma
            .filter { $0.value.scale == scale }
            .keys
            .flatMap { $0.hasSuffix("s") ? [$0] : [$0, "\($0)s"] }
            .sorted { left, right in
                if left.count == right.count {
                    return left < right
                }
                return left.count > right.count
            }
            .map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
    }

    /// What is said for a thousand when only money is meant.
    static let wordForThousand = (word: "grand", symbol: "$", value: Decimal(1_000))

    private static let codes = Set(Locale.commonISOCurrencyCodes)

    /// Whether the word is the code of a currency. Some codes are also words, so only capitals count.
    static func isCode(_ word: String) -> Bool {
        codes.contains(word)
    }

    /// The sign of a code, or its letters when it has none.
    /// - Parameter isNarrow: Whether to leave out what tells the sign from the same one of another country.
    static func sign(of code: String, isNarrow: Bool) -> String {
        let style = Decimal.FormatStyle.Currency(code: code, locale: Locale(identifier: "en_US"))
        return Decimal.zero.formatted(style.precision(.fractionLength(0)).presentation(isNarrow ? .narrow : .standard))
            .filter { !$0.isNumber && !$0.isWhitespace }
    }

    static func isSingular(_ word: String) -> Bool {
        unitsByLemma[word] != nil
    }

    static func unit(for lemma: String?) -> Unit? {
        guard let lemma else { return nil }
        let normalizedLemma = lemma.lowercased()
        if let unit = unitsByLemma[normalizedLemma] {
            return unit
        }
        guard normalizedLemma.hasSuffix("s") else { return nil }
        return unitsByLemma[String(normalizedLemma.dropLast())]
    }

    static func unit(for token: RepairTaggedToken) -> Unit? {
        unit(for: token.lemma) ?? unit(for: token.token.text)
    }
}
