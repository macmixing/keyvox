import XCTest
@testable import KeyVoxStyleRewrite

@MainActor
final class HalfFinishedCorrectionFinisherTests: LinguisticAnalyzerTestCase {
    func testFinishesACorrectionTheModelLeftStanding() async {
        await assertRewrite(
            of: "The van is packed. The ferry leaves at 7 PM. Actually, I mean 8. Bring a coat.",
            answers: [
                "The van is packed. The ferry leaves at 8 PM. Actually, I mean 8. Bring a coat.",
                "The ferry leaves at 8 PM.",
            ],
            requests: "The ferry leaves at 7 PM, actually, I mean 8.",
            result: "The van is packed. The ferry leaves at 8 PM. Bring a coat."
        )
    }

    func testFinishesACorrectionThatIsOnlyCalledOut() async {
        await assertRewrite(
            of: "The ferry leaves at 7 PM. Correction, 8.",
            answers: ["The ferry leaves at 8 PM. Correction, 8.", "The ferry leaves at 8 PM."],
            requests: "The ferry leaves at 7 PM, correction, 8.",
            result: "The ferry leaves at 8 PM."
        )
    }

    func testKeepsWhatWasSaidAfterTheCorrection() async {
        let dictated = "The ferry leaves at 7 PM. Actually, I mean 8, and tell Martin to bring the tent."
        let halfFinished = "The ferry leaves at 8 PM. Actually, I mean 8, and tell Martin to bring the tent."
        let joined = "The ferry leaves at 7 PM, actually, I mean 8, and tell Martin to bring the tent."
        let finished = "The ferry leaves at 8, and tell Martin to bring the tent."

        await assertRewrite(of: dictated, answers: [halfFinished, finished], requests: joined, result: finished)
        await assertRewrite(of: dictated, answers: [halfFinished, "The ferry leaves at 8 PM."], requests: joined, result: halfFinished)
    }

    func testKeepsTheRestOfASentenceAfterAnAbbreviation() async {
        await assertRewrite(
            of: "The ferry leaves at 7 PM. Actually, I mean 8 p.m. on Friday.",
            answers: ["The ferry leaves at 8 PM. Actually, I mean 8 p.m. on Friday.", "The ferry leaves at 8 PM."],
            requests: "The ferry leaves at 7 PM, actually, I mean 8 p.m. on Friday.",
            result: "The ferry leaves at 8 PM. Actually, I mean 8 p.m. on Friday."
        )
    }

    func testAsksOnlyOnceForOtherRewrites() async {
        for (dictated, rewritten) in [
            ("The ferry leaves at 7 PM. Actually, I mean 8.", "The ferry leaves at 8 PM."),
            ("The ferry leaves at 7 PM. The train leaves at 8.", "The ferry leaves at 7 PM. The train leaves at 8."),
            ("Table 7 is ready. Table 8 is next.", "Table 8 is ready. Table 8 is next."),
            ("Order 30 lamps. Not 60.", "Order 60 lamps. Not 60."),
        ] {
            await assertRewrite(of: dictated, answers: [rewritten], requests: nil, result: rewritten)
        }
    }

    private func assertRewrite(
        of dictated: String,
        answers: [String],
        requests passage: String?,
        result expected: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        var answers = answers
        let responder = StyleRewriteTestRecordingResponder(respond: { _ in answers.removeFirst() })
        let runner = TextTransformChunkRunner(
            planner: TextTransformChunkPlanner(tokenCounter: ApproximateTextTransformTokenCounter()),
            responder: responder
        )
        let request = StyleRewriteDictationConfiguration.request(for: .casual, baseText: dictated)!

        let result = await runner.transform(request)

        XCTAssertEqual(result.finalText, expected, file: file, line: line)
        XCTAssertEqual(responder.requestedTexts, [dictated] + (passage.map { [$0] } ?? []), file: file, line: line)
    }
}
