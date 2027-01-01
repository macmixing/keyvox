import KeyVoxLinguistics
import XCTest
@testable import KeyVoxCore

/// Words that are neither an entry nor spelled like one, but sound like one.
@MainActor
final class DictionarySoundMatchingTests: LinguisticAnalyzerTestCase {
    func testUnknownWordBecomesTheEntryItSoundsLike() {
        XCTAssertEqual(
            corrected("We rented a cabin on winapasaki for the summer.", entries: ["Winnipesaukee", "Mnemosyne"]),
            "We rented a cabin on Winnipesaukee for the summer."
        )
    }

    func testSeveralWordsBecomeTheEntryTheySoundLike() {
        XCTAssertEqual(
            corrected("They named the boat nemo sinny after a story.", entries: ["Winnipesaukee", "Mnemosyne"]),
            "They named the boat Mnemosyne after a story."
        )
    }

    func testWordsInCapitalsAreMatchedByTheirSound() {
        XCTAssertEqual(
            corrected("THEY NAMED THE BOAT NEMO SINNY AFTER A STORY.", entries: ["Mnemosyne"]),
            "THEY NAMED THE BOAT Mnemosyne AFTER A STORY."
        )
    }

    func testNameBecomesAnotherSpellingOfItselfOnlyWhenBothAreNames() {
        let text = "I met Reese at the store and we had lunch."
        XCTAssertEqual(corrected(text, entries: ["Rhys"]), "I met Rhys at the store and we had lunch.")
        XCTAssertEqual(corrected(text, entries: ["rhys"]), text)
    }

    func testPossessiveKeepsItsEnding() {
        XCTAssertEqual(
            corrected("We like nemosinny's story the most.", entries: ["Mnemosyne"]),
            "We like Mnemosyne's story the most."
        )
        let text = "We like Mnemosyne's story the most."
        XCTAssertEqual(corrected(text, entries: ["Mnemosyne"]), text)
    }

    func testWordBetweenTwoEntriesStaysAsHeard() {
        let text = "I asked zofeea to come along with us."
        XCTAssertEqual(corrected(text, entries: ["Zsofia"]), "I asked Zsofia to come along with us.")
        XCTAssertEqual(corrected(text, entries: ["Zsofia", "Zophia"]), text)
    }

    func testEverydayWordsThatOnlyResembleAnEntryStay() {
        let text = "We need more time to win a place on the team."
        XCTAssertEqual(corrected(text, entries: ["Winnipesaukee", "Winaplex", "Mortimer", "Nemo"]), text)
    }

    func testWordsApartStayApart() {
        let text = "They named the boat nemo. Sinny told us a story."
        XCTAssertEqual(corrected(text, entries: ["Mnemosyne"]), text)
    }

    func testAbbreviationIsNotReadAsOneOfItsWords() {
        let text = "I will call when Dr. Miller is back in the office."
        XCTAssertEqual(corrected(text, entries: ["Wendrive"]), text)
    }

    func testEntrySaidAloneNeedsEnglishSpeech() {
        XCTAssertEqual(corrected("Winapasaki.", entries: ["Winnipesaukee"], language: "en-US"), "Winnipesaukee.")
        XCTAssertEqual(corrected("Winapasaki.", entries: ["Winnipesaukee"]), "Winapasaki.")
        XCTAssertEqual(corrected("Winapasaki.", entries: ["Winnipesaukee"], language: "de"), "Winapasaki.")
    }

    func testTextInAnotherLanguageStays() {
        let text = "We rented a cabin on winapasaki for the summer."
        XCTAssertEqual(corrected(text, entries: ["Winnipesaukee"], language: "fr"), text)
    }

    private func corrected(_ text: String, entries: [String], language: String? = nil) -> String {
        let matcher = DictionaryMatcher()
        matcher.rebuildIndex(entries: entries.map { DictionaryEntry(phrase: $0) })
        return TextLinguistics.$processingLanguageCode.withValue(language) { matcher.apply(to: text).text }
    }
}
