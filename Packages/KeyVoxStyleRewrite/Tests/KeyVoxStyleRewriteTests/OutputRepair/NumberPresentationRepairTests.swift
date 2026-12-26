import Foundation
import XCTest
@testable import KeyVoxStyleRewrite

final class NumberPresentationRepairTests: LinguisticAnalyzerTestCase {
    func testKeepsDatesWrittenInDigits() {
        assertRepairs([
            (
                original: "The lease starts october twelfth twenty thirty one.",
                rewritten: "The lease starts October 12, 2031.",
                repaired: "The lease starts October 12, 2031."
            ),
            (
                original: "Her birthday is june 4 so book a table.",
                rewritten: "Her birthday is June 4, so book a table.",
                repaired: "Her birthday is June 4, so book a table."
            ),
        ])
    }

    func testKeepsLargeAmountsWithTheirScaleWord() {
        assertRepairs([
            (
                original: "Around four million visitors came through.",
                rewritten: "Around 4 million visitors came through.",
                repaired: "Around 4 million visitors came through."
            ),
            (
                original: "The bridge cost them seven million in the end.",
                rewritten: "The bridge cost them 7 million in the end.",
                repaired: "The bridge cost them 7 million in the end."
            ),
        ])
    }

    func testKeepsHeightsInFeetAndInches() {
        assertRepairs([
            (
                original: "My cousin is five foot nine.",
                rewritten: "My cousin is 5'9.",
                repaired: "My cousin is 5'9."
            ),
        ])
    }

    func testKeepsClockTimesInDigits() {
        assertRepairs([
            (
                original: "The bakery opens at 7 or 8 on Sundays.",
                rewritten: "The bakery opens at 7 or 8 on Sundays.",
                repaired: "The bakery opens at 7 or 8 on Sundays."
            ),
            (
                original: "Practice should start at five, not four.",
                rewritten: "Practice should start at 5, not 4.",
                repaired: "Practice should start at 5, not 4."
            ),
        ])
    }

    func testKeepsRoomAndRouteNumbersInDigits() {
        assertRepairs([
            (
                original: "The meeting moved to room three.",
                rewritten: "The meeting moved to room 3.",
                repaired: "The meeting moved to room 3."
            ),
            (
                original: "Take route 6 until the bridge.",
                rewritten: "Take route 6 until the bridge.",
                repaired: "Take route 6 until the bridge."
            ),
        ])
    }

    func testReplacesWholeNumberSaidWithAnArticle() {
        assertRepairs([
            (
                original: "We sold a hundred and forty six tickets.",
                rewritten: "We sold a hundred and forty six tickets.",
                repaired: "We sold 146 tickets."
            ),
        ])
    }

    func testKeepsDigitGroupingAroundLowLeadingNumber() {
        assertRepairs([
            (
                original: "Ship it to 2,058 Willow Lane.",
                rewritten: "Ship it to 2058 Willow Lane.",
                repaired: "Ship it to 2,058 Willow Lane."
            ),
            (
                original: "The final count is two thousand four hundred and twelve.",
                rewritten: "The final count is 2,412.",
                repaired: "The final count is 2,412."
            ),
        ])
    }

    func testKeepsTheCorrectedNumberAfterASelfCorrection() {
        assertRepairs([
            (
                original: "He worked there forty years forty three actually.",
                rewritten: "He worked there 43 years.",
                repaired: "He worked there 43 years."
            ),
        ])
    }

    func testKeepsBodyWeightInPounds() {
        assertRepairs([
            (
                original: "The puppy weighs about seven pounds now.",
                rewritten: "The puppy weighs about 7 pounds now.",
                repaired: "The puppy weighs about seven pounds now."
            ),
        ])
    }

    private func assertRepairs(
        _ cases: [(original: String, rewritten: String, repaired: String)],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for testCase in cases {
            let output = OutputRepair.repairModelOutput(original: testCase.original, rewritten: testCase.rewritten)
            XCTAssertEqual(output, testCase.repaired, file: file, line: line)
        }
    }
}
