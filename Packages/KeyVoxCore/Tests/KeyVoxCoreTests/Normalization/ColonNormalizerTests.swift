import XCTest
@testable import KeyVoxCore

final class ColonNormalizerTests: LinguisticAnalyzerTestCase {
    private let unrelatedEntries = ["Cueboard", "Leven Time", "sam@example.com", "co", "", " \n"]
        .map { DictionaryEntry(phrase: $0) }

    func testKeepsWordInsideEntryHoweverTheEntryIsWritten() {
        let cases = [
            ("Then we met Kristen Colon downtown", "kristen colon"),
            ("Then we met KRISTEN COLON downtown", "Kristen Colon"),
            ("Then we met Kristen Colón downtown", "Kristen Colon"),
            ("Then we met Kristen Colon downtown", "Kristen Cólon"),
            ("Then we met Kristen Colo\u{301}n downtown", "Kristen Colón"),
            ("Then we met Colin Farrow downtown", "Colin Farrow"),
            ("Then we met Ann Colin Farrow downtown", "  Ann Colin Farrow\n"),
            ("Then we met Dr. Colin, Jr. downtown", "Dr. Colin, Jr."),
            ("Then we met Colin & Sons downtown", "Colin & Sons"),
            ("Then we met Colin\u{200D} Farrow downtown", "Colin\u{200D} Farrow"),
            ("Then we met \u{601}Colin Farrow downtown", "\u{601}Colin Farrow"),
            ("Then we met Col\u{10406}n Farrow downtown", "Col\u{1042E}n Farrow"),
        ]

        for (text, phrase) in cases {
            let entries = unrelatedEntries + [DictionaryEntry(phrase: phrase)]
            XCTAssertNotEqual(normalize(text, unrelatedEntries), text, text)
            XCTAssertEqual(normalize(text, entries), text, phrase)
        }
    }

    func testConvertsWordThatEntryOnlyPartlyCoversOrIsNotWrittenAround() {
        let text = "Then we need colon apples and pears"
        let converted = "Then we need: apples and pears"

        for phrase in ["colo", "olon", "need col", "colon apple", "Kristen Colon", "colonize", "Colin"] {
            XCTAssertEqual(normalize(text, unrelatedEntries + [DictionaryEntry(phrase: phrase)]), converted, phrase)
        }
    }

    func testDecidesEachOccurrenceAgainstItsOwnSurroundings() {
        let entries = unrelatedEntries + [DictionaryEntry(phrase: "Kristen Colon"), DictionaryEntry(phrase: "Colin Farrow")]

        let output = normalize("Then Kristen Colon wrote colon ask Colin Farrow today", entries)

        XCTAssertEqual(output, "Then Kristen Colon wrote: ask Colin Farrow today")
    }

    private func normalize(_ text: String, _ entries: [DictionaryEntry]) -> String {
        ColonNormalizer().normalize(in: text, dictionaryEntries: entries)
    }
}
