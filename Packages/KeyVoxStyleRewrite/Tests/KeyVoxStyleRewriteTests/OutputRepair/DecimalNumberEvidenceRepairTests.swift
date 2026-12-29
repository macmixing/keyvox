import Foundation
import XCTest
@testable import KeyVoxStyleRewrite

final class DecimalNumberEvidenceRepairTests: LinguisticAnalyzerTestCase {
    func testRewriteRepairFormatsSpokenDecimalRun() {
        let output = OutputRepair.repairModelOutput(
            original: "I'm shipping version two point zero tomorrow.",
            rewritten: "I'm shipping version two point zero tomorrow."
        )

        XCTAssertEqual(output, "I'm shipping version 2.0 tomorrow.")
    }

    func testRewriteRepairRestoresSpokenDecimalChangedToDifferentNumber() {
        let cases = [
            (
                original: "I swear open AI has made five point five dumber.",
                rewritten: "I swear open AI has made 10 dumber.",
                repaired: "I swear open AI has made 5.5 dumber."
            ),
            (
                original: "That's five point five.",
                rewritten: "That's five.",
                repaired: "That's 5.5."
            ),
            (
                original: "That's five point five.",
                rewritten: "That's 5 point 5.",
                repaired: "That's 5.5."
            ),
            (
                original: "I swear open AI has made five point five dumber.",
                rewritten: "I swear open AI has made 5 points 5 dumber.",
                repaired: "I swear open AI has made 5.5 dumber."
            ),
            (
                original: "five point six",
                rewritten: "5",
                repaired: "5.6"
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

    func testRewriteRepairRestoresSpokenDecimalFusedToPrefixToken() {
        let cases = [
            (
                original: "Call me crazy, but I literally posted this the day before GPT five point six was launched.",
                rewritten: "Call me crazy, but I literally posted this the day before GPT56 was launched.",
                repaired: "Call me crazy, but I literally posted this the day before GPT-5.6 was launched."
            ),
            (
                original: "GPT five point six was launched.",
                rewritten: "GPT56 was launched.",
                repaired: "GPT-5.6 was launched."
            ),
            (
                original: "We launched GPT five point six.",
                rewritten: "We launched GPT56.",
                repaired: "We launched GPT-5.6."
            ),
            (
                original: "GPT five point six",
                rewritten: "GPT56",
                repaired: "GPT-5.6"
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

    func testRewriteRepairPreservesNumericFractionWidthInSpokenDecimal() {
        let output = OutputRepair.repairModelOutput(
            original: "Version five point 05 shipped.",
            rewritten: "Version 5.5 shipped."
        )

        XCTAssertEqual(output, "Version 5.05 shipped.")
    }

    func testRewriteRepairPreservesSpokenDecimalBeforePastDate() {
        let output = OutputRepair.repairModelOutput(
            original: "I'm pretty sure we reverted five point five three last Tuesday.",
            rewritten: "I'm pretty sure we reverted 5.53 last Tuesday."
        )

        XCTAssertEqual(output, "I'm pretty sure we reverted 5.53 last Tuesday.")
    }

    func testRewriteRepairRestoresSpokenDecimalChangedToTimeShape() {
        let output = OutputRepair.repairModelOutput(
            original: "I'm pretty sure we reverted five point five three yesterday.",
            rewritten: "I'm pretty sure we reverted 5:53 yesterday."
        )

        XCTAssertEqual(output, "I'm pretty sure we reverted 5.53 yesterday.")
    }

    func testRewriteRepairRestoresOriginalDecimalShapeChangedToTimeShape() {
        let output = OutputRepair.repairModelOutput(
            original: "Yeah, we shipped 2.23 yesterday.",
            rewritten: "Yeah, we shipped 2:23 yesterday."
        )

        XCTAssertEqual(output, "Yeah, we shipped 2.23 yesterday.")
    }

    func testRewriteRepairDoesNotPartiallyConvertSpokenTimeClusters() {
        let output = OutputRepair.repairModelOutput(
            original: "The meeting starts at two thirty.",
            rewritten: "The meeting starts at two thirty."
        )

        XCTAssertEqual(output, "The meeting starts at two thirty.")
    }

    func testKeepsDecimalSaidWithoutItsZero() {
        let cases = [
            ("Take point five milligrams before bed.", "Take 0.5 milligrams before bed."),
            ("The rate rose by point twenty five percent.", "The rate rose by 0.25%."),
            ("The rate rose by point two five percent.", "The rate rose by 0.25%."),
            ("The rate rose by point 25 percent this year.", "The rate rose by 0.25% this year."),
            ("Use point oh five grams.", "Use 0.05 grams."),
        ]

        for (original, rewritten) in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), rewritten)
        }
    }

    func testReadsEveryWordOfTheWholePart() {
        for whole in ["twenty six", "twenty-six", "ninety nine", "one hundred and four", "one thousand and twenty six"] {
            let digits = ["twenty six": "26", "twenty-six": "26", "ninety nine": "99", "one hundred and four": "104"][whole] ?? "1,026"
            for (fraction, minor) in [("six", "6"), ("two five", "25"), ("twenty five", "25"), ("oh five", "05")] {
                for (start, end) in [("It took ", " seconds to load."), ("The answer was ", "."), ("Between two and ", " miles.")] {
                    let rewritten = "\(start)\(digits).\(minor)\(end)"
                    XCTAssertEqual(
                        OutputRepair.repairModelOutput(original: "\(start)\(whole) point \(fraction)\(end)", rewritten: rewritten),
                        rewritten
                    )
                }
            }
        }
    }

    func testWritesDecimalsLeftInWordsAsOneNumber() {
        for (words, digits) in [("twenty six point five", "26.5"), ("one hundred and four point five", "104.5")] {
            let dictated = "It took \(words) seconds to load."
            XCTAssertEqual(
                OutputRepair.repairModelOutput(original: dictated, rewritten: dictated),
                "It took \(digits) seconds to load."
            )
        }
    }

    func testCorrectsADecimalWithSeveralWordsInItsWholePart() {
        XCTAssertEqual(
            OutputRepair.repairModelOutput(
                original: "It took twenty six point six seconds to load.",
                rewritten: "It took 25.6 seconds to load."
            ),
            "It took 26.6 seconds to load."
        )
    }

    func testKeepsADecimalWithASpokenZeroAtTheEnd() {
        for (original, rewritten) in [
            ("The rate was point oh three.", "The rate was 0.03."),
            ("The rate was point oh three percent.", "The rate was 0.03%."),
            ("The answer was twenty three point oh.", "The answer was 23.0."),
        ] {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), rewritten)
        }
    }
}
