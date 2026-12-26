import XCTest
@testable import KeyVoxStyleRewrite

final class SpokenWordsRepairTests: LinguisticAnalyzerTestCase {
    func testPutsBackTheWordASwapReplaced() {
        XCTAssertEqual(
            repaired(
                "the plumber said the boiler is knackered and we need another one",
                "The plumber said the boiler is broken, and we need another one.",
                .asSpoken
            ),
            "The plumber said the boiler is knackered, and we need another one."
        )
    }

    func testRemovesAnAddedWordWithoutLeavingAGap() {
        XCTAssertEqual(
            repaired(
                "we should paint the fence before the rain comes",
                "We should paint the wooden fence before the rain comes.",
                .asSpoken
            ),
            "We should paint the fence before the rain comes."
        )
    }

    func testPutsBackALostParagraphWithItsBreaks() {
        let original = "The roof is finished.\n\nThe gutters still leak above the kitchen window. The builder returns on Thursday.\n\nCall me tonight."

        XCTAssertEqual(repaired(original, "The roof is finished.\n\nCall me tonight.", .asSpoken), original)
        XCTAssertEqual(repaired(original, "The roof is finished.\n\nCall me tonight.", .mayReword), original)
    }

    func testPutsBackLostListLines() {
        let original = "Bring these:\n\n- sleeping bags\n- a camping stove\n- waterproof matches\n- the big tent"

        XCTAssertEqual(repaired(original, "Bring these:\n\n- sleeping bags\n- the big tent", .asSpoken), original)
    }

    func testCapitalizesARestoredSentenceStart() {
        XCTAssertEqual(
            repaired(
                "the dentist moved my appointment to friday afternoon so can you collect the kids",
                "Can you collect the kids?",
                .asSpoken
            ),
            "The dentist moved my appointment to friday afternoon so can you collect the kids?"
        )
    }

    func testKeepsOrdinaryCleanup() {
        let cases = [
            ("um the the gardener uh trimmed both hedges", "The gardener trimmed both hedges."),
            ("let's meet at three no wait at four by the station", "Let's meet at four by the station."),
            ("she planted some she planted some tulips by the gate", "She planted some tulips by the gate."),
            ("doctor Patel moved the screen saver settings", "Dr. Patel moved the screensaver settings."),
        ]

        for (original, rewritten) in cases {
            XCTAssertEqual(repaired(original, rewritten, .asSpoken), rewritten)
            XCTAssertEqual(repaired(original, rewritten, .mayReword), rewritten)
        }
    }

    func testRewordingStyleKeepsOtherFormsOfSaidWords() {
        let rewritten = "She isn't going to call because he went home."

        XCTAssertEqual(repaired("she ain't gonna call because he goes home", rewritten, .mayReword), rewritten)
    }

    func testRewordingStyleUndoesAChangedName() {
        XCTAssertEqual(
            repaired("please forward this to Marguerite today", "Please forward this to Margaret today.", .mayReword),
            "Please forward this to Marguerite today."
        )
    }

    func testDoesNotRestoreARecognizerLoop() {
        let loop = Array(repeating: "over there", count: 40).joined(separator: " ")
        let rewritten = "We left the keys nearby and drove home."

        XCTAssertEqual(repaired("we left the keys \(loop) and drove home", rewritten, .asSpoken), rewritten)
    }

    private func repaired(_ original: String, _ rewritten: String, _ wording: RewriteWording) -> String {
        OutputRepair.repairModelOutput(original: original, rewritten: rewritten, wording: wording)
    }
}
