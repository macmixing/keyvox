import XCTest
@testable import KeyVoxStyleRewrite

final class DictionaryWordRepairTests: LinguisticAnalyzerTestCase {
    private func repaired(_ rewritten: String, dictated: String, entries: String...) -> String {
        DictionaryWordRepair(entries: entries).repair(original: dictated, rewritten: rewritten)
    }

    func testWritesTheSameWordsTheWayTheEntryIsSpelled() {
        XCTAssertEqual(
            repaired("I moved tinyforge and Plot Ridge to the new box.", dictated: "um I moved tinyForge and PlotRidge to the new box", entries: "tinyForge", "PlotRidge"),
            "I moved tinyForge and PlotRidge to the new box."
        )
        XCTAssertEqual(
            repaired("Give it to Oda, Brenlow today.", dictated: "give it to Oda Brenlow today", entries: "Oda Brenlow"),
            "Give it to Oda Brenlow today."
        )
        XCTAssertEqual(
            repaired("Oda, Brenlow, and Finch are late.", dictated: "Oda Brenlow and Finch are late", entries: "Oda Brenlow"),
            "Oda Brenlow and Finch are late."
        )
    }

    func testKeepsThePluralAndPossessiveOfTheRewrite() {
        XCTAssertEqual(
            repaired("The quills are late and brenlow's is early.", dictated: "the Quills are late and Brenlow's is early", entries: "Quill", "Brenlow"),
            "The Quills are late and Brenlow's is early."
        )
    }

    func testKeepsNumberWordsAndSignsOfAnEntry() {
        XCTAssertEqual(
            repaired("We read 200 Small Boats at Harbor & Finch.", dictated: "we read Two Hundred Small Boats at Harbor and Finch", entries: "Two Hundred Small Boats", "Harbor and Finch"),
            "We read Two Hundred Small Boats at Harbor and Finch."
        )
    }

    func testEntryWithoutCapitalsOnlyTakesOneAtTheStartOfASentence() {
        XCTAssertEqual(
            repaired("Plotkit is slow. I like Plotkit.", dictated: "plotkit is slow. I like plotkit", entries: "plotkit"),
            "Plotkit is slow. I like plotkit."
        )
        XCTAssertEqual(
            repaired("TinyForge is slow.", dictated: "tinyForge is slow", entries: "tinyForge"),
            "tinyForge is slow."
        )
    }

    func testRemovesALetterTheRewriteAddedToAnEntry() {
        XCTAssertEqual(
            repaired("We saw Brenelow's team and the Plotrkit demo.", dictated: "we saw Brenlow's team and the Plotkit demo", entries: "Brenlow", "Plotkit"),
            "We saw Brenlow's team and the Plotkit demo."
        )
        let rewritten = "We painted the shelter today."
        XCTAssertEqual(repaired(rewritten, dictated: "we painted the Sheltar today", entries: "Sheltar"), rewritten)
        let corrected = "Send it to Brenelow."
        XCTAssertEqual(repaired(corrected, dictated: "send it to Brenlow, no, Brenelow", entries: "Brenlow"), corrected)
    }

    func testAnEntryTheRewriteRemovedStaysGone() {
        let rewritten = "Send it to Brenlow."
        XCTAssertEqual(repaired(rewritten, dictated: "send it to Quill, no wait, to Brenlow", entries: "Quill", "Brenlow"), rewritten)
    }

    func testOnlyTheDictatedEntryComesBack() {
        let rewritten = "The quill is on the desk."
        XCTAssertEqual(repaired(rewritten, dictated: "the quill is on the desk", entries: "Quill"), rewritten)
        XCTAssertEqual(
            repaired("I lent the quill to quill.", dictated: "I lent the quill to Quill", entries: "Quill"),
            "I lent the quill to Quill."
        )
        XCTAssertEqual(repaired("We tried tranquil music.", dictated: "we tried Tranquil music", entries: "Tran"), "We tried tranquil music.")
    }

    func testOtherWordsInPlaceOfAnEntryStay() {
        let rewritten = "We stayed for six weeks at the plot ridge."
        XCTAssertEqual(
            repaired(rewritten, dictated: "we stayed for Sixwicks at the PlotRidge", entries: "Sixwick", "PlotRidge"),
            rewritten
        )
    }

    func testMarksOfAnEntryDoNotReplaceTheMarksOrSpacesAfterIt() {
        XCTAssertEqual(
            repaired("We like Brenlow Ltd! It is good.", dictated: "we like Brenlow Ltd.! it is good", entries: "Brenlow Ltd."),
            "We like Brenlow Ltd.! It is good."
        )
        XCTAssertEqual(
            repaired("The lumo was fun.", dictated: "the Lumo 🎉 was fun", entries: "Lumo 🎉"),
            "The Lumo 🎉 was fun."
        )
    }

    func testTheLongerOfTwoOverlappingEntriesWins() {
        for entries in [["Lumo", "Lumo+"], ["Lumo+", "Lumo"]] {
            let repair = DictionaryWordRepair(entries: entries)
            XCTAssertEqual(repair.repair(original: "I like Lumo and Lumo+", rewritten: "I like lumo and lumo."), "I like Lumo and Lumo+.")
        }
        XCTAssertEqual(
            repaired("I ate at Brenlows.", dictated: "I ate at Brenlow's", entries: "Brenlow", "Brenlow's"),
            "I ate at Brenlow's."
        )
    }

    func testACapitalAtTheStartOfASentenceDoesNotProveAnEntry() {
        let rewritten = "I hope so, may we come?"
        XCTAssertEqual(repaired(rewritten, dictated: "I hope so. May we come?", entries: "May"), rewritten)
        XCTAssertEqual(
            repaired("It is late, and quill is out.", dictated: "it is late. Quill is out", entries: "Quill"),
            "It is late, and Quill is out."
        )
    }

    func testOrdinaryWordsInPlaceOfAnEntryStayAtTheStartOfASentence() {
        for rewritten in ["Red boats are fast.", "I know red boats are fast."] {
            XCTAssertEqual(repaired(rewritten, dictated: "RedBoats are fast", entries: "RedBoats"), rewritten)
        }
    }

    func testAKnownWordWithOneLetterMoreStays() {
        let rewritten = "We had dessert outside."
        XCTAssertEqual(repaired(rewritten, dictated: "we had Desert outside", entries: "Desert"), rewritten)
    }
}
