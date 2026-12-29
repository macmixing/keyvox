import Foundation
import XCTest
@testable import KeyVoxStyleRewrite

final class NumberEvidenceRepairTests: LinguisticAnalyzerTestCase {
    func testRewriteRepairRemovesCommaLeftByDeletedMiddleTokens() {
        let output = OutputRepair.repairModelOutput(
            original: "Hey, um what are you doing, um tomorrow?",
            rewritten: "Hey, what are you doing, tomorrow?"
        )

        XCTAssertEqual(output, "Hey, what are you doing tomorrow?")
    }

    func testRewriteRepairRestoresSentenceOpeningCommaAroundDeletedTokens() {
        let output = OutputRepair.repairModelOutput(
            original: "Phase three. Yo, um what are you doing?",
            rewritten: "Phase three. Yo what are you doing?"
        )

        XCTAssertEqual(output, "Phase three. Yo, what are you doing?")
    }

    func testRewriteRepairRestoresTrailingChangedNumberEvidence() {
        let output = OutputRepair.repairModelOutput(
            original: "Okay, now I want you to fix the evidence crop progress bar and then I want you to run a test on test thirty.",
            rewritten: "Okay, now I want you to fix the evidence crop progress bar and then I want you to run a test 3."
        )

        XCTAssertEqual(
            output,
            "Okay, now I want you to fix the evidence crop progress bar and then I want you to run a test on test 30."
        )
    }

    func testRewriteRepairRestoresDeletedLowNumberEvidence() {
        let output = OutputRepair.repairModelOutput(
            original: "Yeah, I'll probably meet you two tomorrow.",
            rewritten: "Yeah, I'll probably meet you tomorrow."
        )

        XCTAssertEqual(output, "Yeah, I'll probably meet you two tomorrow.")
    }

    func testRewriteRepairRestoresDeletedListCueFromRawDictationVariant() {
        let cases = [
            (
                original: "I need to pick up one thing from the store. Wait, maybe two. One, apples. Two, bananas.",
                rewritten: "I need to pick up one thing from the store. Wait, maybe 2. Apples. 2, bananas.",
                repaired: "I need to pick up one thing from the store. Wait, maybe two. One, Apples. Two, bananas."
            ),
            (
                original: "I need to pick up one thing from the store. Wait, maybe two. One. Apples. Two. Bananas.",
                rewritten: "I need to pick up one thing from the store. Wait, maybe 2. Apples. 2. Bananas.",
                repaired: "I need to pick up one thing from the store. Wait, maybe two. One. Apples. Two. Bananas."
            ),
        ]

        for testCase in cases {
            let output = OutputRepair.repairModelOutput(
                original: testCase.original,
                rewritten: testCase.rewritten
            )

            XCTAssertEqual(output, testCase.repaired)
        }
    }

    func testRewriteRepairRestoresChangedConnectorBasedHundredsFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "That's seven hundred and fifty gigabytes.",
            rewritten: "That's 705 gigabytes."
        )

        XCTAssertEqual(output, "That's 750 gigabytes.")
    }

    func testRewriteRepairRestoresChangedChunkedHundredsFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "It has two hundred and twenty one views so far.",
            rewritten: "It has 2021 views so far."
        )

        XCTAssertEqual(output, "It has 221 views so far.")
    }

    func testRewriteRepairRestoresChangedNumberEvidenceFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "I'm pretty sure we reverted five point five three yesterday.",
            rewritten: "I'm pretty sure we reverted 5.33 yesterday."
        )

        XCTAssertEqual(output, "I'm pretty sure we reverted 5.53 yesterday.")
    }

    func testRewriteRepairRestoresChangedCompositeNumberEvidenceFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "I'm pretty sure we reverted nine hundred and two yesterday.",
            rewritten: "I'm pretty sure we reverted 912 yesterday."
        )

        XCTAssertEqual(output, "I'm pretty sure we reverted 902 yesterday.")
    }

    func testRewriteRepairRestoresChangedNumericDigitEvidenceFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "I'm pretty sure we reverted 902 yesterday.",
            rewritten: "I'm pretty sure we reverted 912 yesterday."
        )

        XCTAssertEqual(output, "I'm pretty sure we reverted 902 yesterday.")
    }

    func testRewriteRepairRestoresSpokenOhDigitSequenceFromOriginalDictation() {
        let output = OutputRepair.repairModelOutput(
            original: "Stay on this branch and review PR one oh seven.",
            rewritten: "Stay on this branch and review PR 17."
        )

        XCTAssertEqual(output, "Stay on this branch and review PR 107.")
    }

    func testRewriteRepairRestoresOriginalGapWhenModelInsertsUnsupportedNumberEvidence() {
        let cases = [
            (
                original: "It's gonna be massive in about a few weeks.",
                rewritten: "It's going to be massive in about 5 weeks.",
                repaired: "It's going to be massive in about a few weeks."
            ),
            (
                original: "I'm pretty sure that'll happen after about a few weeks.",
                rewritten: "I'm pretty sure that'll happen after about 5 weeks.",
                repaired: "I'm pretty sure that'll happen after about a few weeks."
            ),
        ]

        for testCase in cases {
            let output = OutputRepair.repairModelOutput(
                original: testCase.original,
                rewritten: testCase.rewritten
            )

            XCTAssertEqual(output, testCase.repaired)
        }
    }

    func testRewriteRepairRemovesUnsupportedCurrencyFromChangedNumberEvidence() {
        let output = OutputRepair.repairModelOutput(
            original: "But like only if there's the word hundred in front of it.",
            rewritten: "But like only if there's the word $1 in front of it."
        )

        XCTAssertEqual(output, "But like only if there's the word hundred in front of it.")
    }

    func testRewriteRepairRemovesUnsupportedCurrencyBesideExistingCurrencyEvidence() {
        let output = OutputRepair.repairModelOutput(
            original: "I paid $5, but the word hundred stays.",
            rewritten: "I paid $5, but the word $100 stays."
        )

        XCTAssertEqual(output, "I paid $5, but the word hundred stays.")
    }

    func testRewriteRepairRemovesUnsupportedCurrencyAtTextBoundaries() {
        let cases = [
            (
                original: "Hundred people came.",
                rewritten: "$100 people came."
            ),
            (
                original: "The label says hundred.",
                rewritten: "The label says $100."
            ),
        ]

        for testCase in cases {
            let output = OutputRepair.repairModelOutput(
                original: testCase.original,
                rewritten: testCase.rewritten
            )

            XCTAssertEqual(output, testCase.original)
        }
    }

    func testKeepsListTheModelMadeFromSpokenNumbers() {
        let cases = [
            (
                "One, we need money. Two, we need time. Three, we need people.",
                "1. We need money.\n2. We need time.\n3. We need people."
            ),
            (
                "First, we need money. Second, we need time. Third, we need people.",
                "1. We need money.\n2. We need time.\n3. We need people."
            ),
            ("One, we need money. Two, we need time.", "1) We need money.\n2) We need time."),
        ]

        for (original, rewritten) in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), rewritten)
        }
    }

    func testReadsNumbersTooLargeToCalculateWith() {
        for text in [
            "It could be 10 to 1,000,000,000,000,000,000 atoms.",
            "It could be 10 to 1,000,000,000,000,000,000,000,000 atoms.",
            "She lives at 9223372036854775808 North Twelfth Street.",
        ] {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: text, rewritten: text), text)
        }
    }

    func testReadsALongRunOfTensAndUnits() {
        let tens = ["twenty", "thirty", "forty"]
        let units = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
        let counted = tens.flatMap { ten in units.map { "\(ten) \($0)" } }.joined(separator: " ")
        let written = [20, 30, 40].flatMap { ten in (1...9).map { String(ten + $0) } }.joined(separator: ", ")
        let rewritten = "He counted \(written) out loud."

        let output = OutputRepair.repairModelOutput(
            original: "He counted \(counted) out loud.",
            rewritten: rewritten
        )

        XCTAssertEqual(output, rewritten)
    }
}
