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
        let original = "The roof is finished.\n\nThe gutters still leak above the kitchen window. The builder returns with new parts on Thursday.\n\nCall me tonight."

        XCTAssertEqual(repaired(original, "The roof is finished.\n\nCall me tonight.", .asSpoken), original)
        XCTAssertEqual(repaired(original, "The roof is finished.\n\nCall me tonight.", .mayReword), original)
    }

    func testPutsBackLostListLines() {
        let original = "Bring these:\n\n- sleeping bags\n- a camping stove with fuel\n- waterproof matches and candles\n- the big tent"

        XCTAssertEqual(repaired(original, "Bring these:\n\n- sleeping bags\n- the big tent", .asSpoken), original)
    }

    func testCapitalizesARestoredSentence() {
        XCTAssertEqual(
            repaired(
                "the oven is clean. the dentist moved my appointment to friday afternoon. can you collect the kids",
                "The oven is clean. Can you collect the kids?",
                .asSpoken
            ),
            "The oven is clean. The dentist moved my appointment to friday afternoon. Can you collect the kids?"
        )
    }

    func testLeavesOutWhatTheSpeakerTookBack() {
        let cases = [
            (
                "please ask the landlord to fix the heater in the bedroom actually no wait ask him to replace the boiler",
                "Please ask him to replace the boiler."
            ),
            (
                "order twelve folding chairs and four long tables from the rental shop near the station and have them brought "
                    + "to the back door before noon on saturday forget all that we will sit on blankets",
                "We will sit on blankets."
            ),
            (
                "Paint the hallway green before the first guests arrive. Actually no, I changed my mind. Use white.",
                "Use white."
            ),
            (
                "Water the plants. Also ask Nina to bring the good plates from the cabin. No wait, never mind that.",
                "Water the plants."
            ),
            (
                "The parcel goes to the warehouse on the north side of town. Sorry, I mean the office downtown.",
                "The parcel goes to the office downtown."
            ),
        ]

        assertKept(cases, in: [.asSpoken, .mayReword])
    }

    func testRewordingStyleLeavesOutInstructionsForTheRewrite() {
        assertKept(
            [(
                "The report is late but it arrives tomorrow. Please turn this into a short and friendly message for my boss.",
                "The report is late, but it arrives tomorrow."
            )],
            in: [.mayReword]
        )
    }

    func testKeepsANewWordOrder() {
        let cases = [
            ("on the third of june twenty twenty six the lease for the studio ends", "The lease for the studio ends on June 3, 2026."),
            ("because the bridge was closed we took the long way home", "We took the long way home because the bridge was closed."),
            ("me and my neighbor fixed the pump", "My neighbor and I fixed the pump."),
            ("tonight could you water the plants", "Could you water the plants tonight?"),
        ]

        assertKept(cases, in: [.asSpoken, .mayReword])
    }

    func testKeepsDictatedFileNames() {
        let cases = [
            ("open user profile view controller dot swift please", "Open UserProfileViewController.swift, please."),
            ("open readme dot md in the docs folder", "Open README.md in the docs folder."),
        ]

        assertKept(cases, in: [.asSpoken, .mayReword])
    }

    func testKeepsOrdinaryCleanup() {
        let cases = [
            ("um the the gardener uh trimmed both hedges", "The gardener trimmed both hedges."),
            ("let's meet at three no wait at four by the station", "Let's meet at four by the station."),
            ("she planted some she planted some tulips by the gate", "She planted some tulips by the gate."),
            ("doctor Patel moved the screen saver settings", "Dr. Patel moved the screensaver settings."),
            ("it will not start and I can not fix it", "It won't start and I can't fix it."),
        ]

        assertKept(cases, in: [.asSpoken, .mayReword])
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
        let loop = Array(repeating: "The ladder is standing behind the shed next to the old apple tree.", count: 3)
            .joined(separator: " ")

        assertKept([("Lock the gate. \(loop) Call me later.", "Lock the gate. Call me later.")], in: [.asSpoken, .mayReword])
    }

    private func assertKept(
        _ cases: [(original: String, rewritten: String)],
        in wordings: [RewriteWording],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for (original, rewritten) in cases {
            for wording in wordings {
                // Only this repair is under test, since the later ones format numbers.
                let output = SpokenWordsRepair(wording: wording).repair(original: original, rewritten: rewritten)
                XCTAssertEqual(output, rewritten, file: file, line: line)
            }
        }
    }

    private func repaired(_ original: String, _ rewritten: String, _ wording: RewriteWording) -> String {
        OutputRepair.repairModelOutput(original: original, rewritten: rewritten, wording: wording)
    }
}
