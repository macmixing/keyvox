import Foundation
import XCTest
@testable import KeyVoxStyleRewrite

final class NumberSeparatorEvidenceRepairTests: LinguisticAnalyzerTestCase {
    func testRewriteRepairRepairsDotSeparatedTimeShape() {
        let output = OutputRepair.repairModelOutput(
            original: "Tell John, uh, like, immediately, it starts at 5.30 and it's 10 bucks.",
            rewritten: "Tell John like immediately, it starts at 5.30 and it's $10."
        )

        XCTAssertEqual(output, "Tell John like immediately, it starts at 5:30 and it's $10.")
    }

    func testRewriteRepairRepairsDotSeparatedPastTimeShape() {
        let output = OutputRepair.repairModelOutput(
            original: "Yeah, we met at 2.30 yesterday.",
            rewritten: "Yeah, we met at 2.30 yesterday."
        )

        XCTAssertEqual(output, "Yeah, we met at 2:30 yesterday.")
    }

    func testRewriteRepairRepairsDotSeparatedTimeShapeAcrossInterveningWords() {
        let output = OutputRepair.repairModelOutput(
            original: "The concert is gonna start at like um maybe 5.30.",
            rewritten: "The concert is gonna start at like um maybe 5.30."
        )

        XCTAssertEqual(output, "The concert is gonna start at like um maybe 5:30.")
    }

    func testRewriteRepairRepairsObservedWhisperTimeBeforeInterjection() {
        let output = OutputRepair.repairModelOutput(
            original: "Can you meet me there at 5.30 please?",
            rewritten: "Can you meet me there at 5.30 please?"
        )

        XCTAssertEqual(output, "Can you meet me there at 5:30 please?")
    }

    func testRewriteRepairRepairsObservedWhisperTerminalTime() {
        let output = OutputRepair.repairModelOutput(
            original: "Can you meet me there at 5.30?",
            rewritten: "Can you meet me there at 5.30?"
        )

        XCTAssertEqual(output, "Can you meet me there at 5:30?")
    }

    func testRewriteRepairPreservesModelCorrectedPeriodTerminatedTimeWhenTaggingIsUnavailable() {
        let repair = NumberSeparatorEvidenceRepair(taggedTokens: Self.unavailableTaggedTokens(in:))
        let output = repair.repair(
            original: "Tell John to meet me there at 5.30.",
            rewritten: "Tell John to meet me there at 5:30."
        )

        XCTAssertEqual(output, "Tell John to meet me there at 5:30.")
    }

    func testRewriteRepairRepairsObservedPolishedNoOpTerminalTime() {
        let output = OutputRepair.repairModelOutput(
            original: "Can you meet me there at 4.30?",
            rewritten: "Can you meet me there at 4.30?"
        )

        XCTAssertEqual(output, "Can you meet me there at 4:30?")
    }

    func testRewriteRepairPreservesModelCorrectedObservedWhisperTerminalTime() {
        let output = OutputRepair.repairModelOutput(
            original: "Can you meet me there at 5.30?",
            rewritten: "Can you meet me there at 5:30?"
        )

        XCTAssertEqual(output, "Can you meet me there at 5:30?")
    }

    func testRewriteRepairRepairsObservedWhisperTimeAtAnySentencePosition() {
        let cases = [
            (
                original: "Can you meet me there at 5.30? I will send the address next.",
                repaired: "Can you meet me there at 5:30? I will send the address next."
            ),
            (
                original: "I will send the address next. Can you meet me there at 5.30? Let me know.",
                repaired: "I will send the address next. Can you meet me there at 5:30? Let me know."
            ),
            (
                original: "I will send the address next. Let me know. Can you meet me there at 5.30?",
                repaired: "I will send the address next. Let me know. Can you meet me there at 5:30?"
            ),
        ]

        for testCase in cases {
            let output = OutputRepair.repairModelOutput(
                original: testCase.original,
                rewritten: testCase.original
            )

            XCTAssertEqual(output, testCase.repaired)
        }
    }

    func testKeepsTimeTheModelCorrectedAnywhereInASentence() {
        let cases = [
            ("The concert is at 5. No, 5.30.", "The concert is at 5:30."),
            ("Be there at 5.30, not 6.", "Be there at 5:30, not 6."),
            ("I'll be home by 6.30 and then we can eat.", "I'll be home by 6:30 and then we can eat."),
            ("It's 5.30 already.", "It's 5:30 already."),
        ]

        for (original, rewritten) in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), rewritten)
        }
    }

    func testKeepsDecimalTheModelLeftBehindAPreposition() {
        let cases = [
            "Her average went from 3.25 to 3.50.",
            "My rating dropped to 4.45.",
            "Multiply it by 1.15.",
            "My average at home is 3.45.",
        ]

        for text in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: text, rewritten: text), text)
        }
    }

    func testRestoresDecimalWithAUnitChangedToTimeShape() {
        let output = OutputRepair.repairModelOutput(
            original: "The river is at 6.15 feet.",
            rewritten: "The river is at 6:15 feet."
        )

        XCTAssertEqual(output, "The river is at 6.15 feet.")
    }

    func testRestoresValueTheModelChangedToTimeShape() {
        let cases = [
            "The measurement is 5.30.",
            "Is the measurement 5.30?",
            "The width of the door is 3.45.",
            "The temperature is at 5.20 now.",
            "The tank holds 4.15 liters.",
        ]

        for text in cases {
            let rewritten = text.replacingOccurrences(of: #"(\d)\.(\d)"#, with: "$1:$2", options: .regularExpression)
            XCTAssertEqual(OutputRepair.repairModelOutput(original: text, rewritten: rewritten), text)
        }
    }

    func testKeepsTimeNextToAValue() {
        let cases = [
            ("The meeting was 4.45 yesterday.", "The meeting was 4:45 yesterday."),
            ("The meeting about the temperature is 5.30.", "The meeting about the temperature is 5:30."),
            ("Can you check the pressure at 5.30?", "Can you check the pressure at 5:30?"),
        ]

        for (original, rewritten) in cases {
            XCTAssertEqual(OutputRepair.repairModelOutput(original: original, rewritten: rewritten), rewritten)
        }
    }

    func testRewriteRepairPreservesObservedWhisperVersion() {
        let output = OutputRepair.repairModelOutput(
            original: "Please install version 5.30.",
            rewritten: "Please install version 5.30."
        )

        XCTAssertEqual(output, "Please install version 5.30.")
    }

    func testRewriteRepairPreservesObservedWhisperDecimal() {
        let output = OutputRepair.repairModelOutput(
            original: "The measurement is 5.30.",
            rewritten: "The measurement is 5.30."
        )

        XCTAssertEqual(output, "The measurement is 5.30.")
    }

    func testRewriteRepairPreservesObservedWhisperPercentDecimal() {
        let output = OutputRepair.repairModelOutput(
            original: "The rate is 5.30%.",
            rewritten: "The rate is 5.30%."
        )

        XCTAssertEqual(output, "The rate is 5.30%.")
    }

    private static func unavailableTaggedTokens(in text: String) -> [RepairTaggedToken] {
        RepairTokenization.wordTokens(in: text).map {
            RepairTaggedToken(token: $0, tag: .otherWord, lemma: nil)
        }
    }
}
