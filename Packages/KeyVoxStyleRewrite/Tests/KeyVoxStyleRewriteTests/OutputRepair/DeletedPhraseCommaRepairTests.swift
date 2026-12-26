import Foundation
import XCTest
@testable import KeyVoxStyleRewrite

final class DeletedPhraseCommaRepairTests: LinguisticAnalyzerTestCase {
    func testKeepsPauseAfterRemovedFiller() {
        assertRepairs([
            (
                original: "Every weekend, um, honestly, we end up at the lake.",
                rewritten: "Every weekend, honestly, we end up at the lake.",
                repaired: "Every weekend, honestly, we end up at the lake."
            ),
            (
                original: "They live in Bristol, uh, right next to the harbor.",
                rewritten: "They live in Bristol, right next to the harbor.",
                repaired: "They live in Bristol, right next to the harbor."
            ),
        ])
    }

    func testKeepsPauseAfterARepeatedWord() {
        assertRepairs([
            (
                original: "No, no, leave the window open.",
                rewritten: "No, leave the window open.",
                repaired: "No, leave the window open."
            ),
        ])
    }

    func testDropsFillerCommasInsideAPhrase() {
        assertRepairs([
            (
                original: "We fixed the, um, printer this morning.",
                rewritten: "We fixed the, printer this morning.",
                repaired: "We fixed the printer this morning."
            ),
        ])
    }

    func testAddsNoCommaBetweenSubjectAndVerb() {
        assertRepairs([
            (
                original: "Somebody, um, called about the couch.",
                rewritten: "Somebody called about the couch.",
                repaired: "Somebody called about the couch."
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
