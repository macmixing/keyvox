import XCTest
@testable import KeyVoxStyleRewrite

final class SkippedPassageComparisonTests: XCTestCase {
    func testFindsTheStretchBetweenTwoRepeatedPhrases() {
        XCTAssertEqual(
            skippedTexts(
                dictated: "Hi there. Please bring the ladder from the garage, paint both window frames green, and call Marta about tiles. Please bring the invoices on Friday.",
                rewritten: "Hi there. Please bring the invoices on Friday."
            ),
            ["Please bring the ladder from the garage, paint both window frames green, and call Marta about tiles."]
        )
    }

    func testFindsEveryStretchOfOneRewrite() {
        let first = "The north trail floods every spring, so hikers should carry spare boots, maps, and rope."
        let second = "Our kitchen serves soup, bread, roasted peppers, lentils, cheese, and lemon cake until nine tonight."
        XCTAssertEqual(
            skippedTexts(
                dictated: "Welcome to camp. \(first) Dinner starts at six. \(second) Sleep well.",
                rewritten: "Welcome to camp. Dinner starts at six. Sleep well."
            ),
            [first, second]
        )
    }

    func testAcceptsRemovedStuttersFillersAndCorrections() {
        let cases = [
            (
                "So we should we should meet at the we should meet at the library at the main library tomorrow at noon before the concert.",
                "We should meet at the main library tomorrow at noon before the concert."
            ),
            (
                "The report is um you know like kind of sort of well okay I mean you know just actually finished.",
                "The report is finished."
            ),
            (
                "Order twelve blue chairs for the front room by Tuesday, no wait, sorry, order twelve green chairs for the front room by Thursday.",
                "Order twelve green chairs for the front room by Thursday."
            ),
        ]
        for (dictated, rewritten) in cases {
            XCTAssertEqual(skippedTexts(dictated: dictated, rewritten: rewritten), [], dictated)
        }
    }

    private func skippedTexts(dictated: String, rewritten: String) -> [String] {
        let comparison = SkippedPassageComparison(dictated: dictated, rewritten: rewritten)
        let joiner = SkippedPassageJoiner(comparison: comparison)
        return comparison.passages.map(joiner.dictatedText)
    }
}
