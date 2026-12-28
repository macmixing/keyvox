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
                original: "They all shouted yes, yes, tickets were left.",
                rewritten: "They all shouted yes, tickets were left.",
                repaired: "They all shouted yes, tickets were left."
            ),
        ])
    }

    func testKeepsPauseBeforeAnotherClause() {
        assertRepairs([
            (
                original: "The ferry was late, um so we walked home.",
                rewritten: "The ferry was late, so we walked home.",
                repaired: "The ferry was late, so we walked home."
            ),
            (
                original: "As of June 9, 2031, uh, parking is free.",
                rewritten: "As of June 9, 2031, parking is free.",
                repaired: "As of June 9, 2031, parking is free."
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

    func testKeepsCommasTheSentenceNeedsWithoutTheFiller() {
        let cases = [
            ("We need eggs, um, milk, and bread for the party.", "We need eggs, milk, and bread for the party."),
            ("After lunch, um, Sarah called about the couch.", "After lunch, Sarah called about the couch."),
            ("If you see her, um, say hi for me.", "If you see her, say hi for me."),
            ("On May 5, um, 2024, we left for Norway.", "On May 5, 2024, we left for Norway."),
            ("When it is cold, uh, people stay home.", "When it is cold, people stay home."),
            ("We went to the store, um the one by the lake.", "We went to the store, the one by the lake."),
        ]
        assertRepairs(cases.map { (original: $0.0, rewritten: $0.1, repaired: $0.1) })
    }

    func testKeepsTheCommaAfterAnOpeningThatEndsLikeAPhrase() {
        for opening in ["After that", "Because of that", "Other than that", "Once the power is back on", "If so", "The next day"] {
            for rest in ["sales went up.", "people stay home.", "John called me."] {
                assertRepairs([(
                    original: "\(opening), um, \(rest)",
                    rewritten: "\(opening), \(rest)",
                    repaired: "\(opening), \(rest)"
                )])
            }
        }
    }

    func testRemovesCommasThatSplitAClause() {
        assertRepairs([
            (original: "I met, um, John yesterday.", rewritten: "I met, John yesterday.", repaired: "I met John yesterday."),
            (original: "The price, um, went up.", rewritten: "The price, went up.", repaired: "The price went up."),
            (
                original: "The meeting is on, um, Tuesday.",
                rewritten: "The meeting is on, Tuesday.",
                repaired: "The meeting is on Tuesday."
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
