import XCTest
@testable import KeyVoxStyleRewrite

@MainActor
final class WholeHourTimesTests: LinguisticAnalyzerTestCase {
    func testLeavesOutTheMinutesOfAFullHourAndWritesThemBack() {
        let times = WholeHourTimes(dictated: "Open from 9:00 AM to 12:30 PM, then 2:00 PM.")

        XCTAssertEqual(times.shortened, "Open from 9 AM to 12:30 PM, then 2 PM.")
        XCTAssertEqual(times.restored(in: "Open from 9 a.m. to 12:30 PM, then 2 PM."), "Open from 9:00 a.m. to 12:30 PM, then 2:00 PM.")
    }

    func testLeavesOtherTimesAlone() {
        let withoutMeridiem = WholeHourTimes(dictated: "The ratio at 5:00 was 3.10 to 1.")
        XCTAssertEqual(withoutMeridiem.shortened, "The ratio at 5:00 was 3.10 to 1.")
        XCTAssertEqual(withoutMeridiem.restored(in: "It opens at 5 PM."), "It opens at 5 PM.")

        let mixed = WholeHourTimes(dictated: "From 5 PM to 6:00 PM.")
        XCTAssertEqual(mixed.restored(in: mixed.shortened), "From 5 PM to 6:00 PM.")

        let bothHalves = WholeHourTimes(dictated: "From 8:00 AM to 8 PM.")
        XCTAssertEqual(bothHalves.restored(in: bothHalves.shortened), "From 8:00 AM to 8 PM.")
    }

    func testCorrectedHourKeepsTheDictatedForm() async throws {
        for style in [StyleRewriteStyle.casual, .polished] {
            let responder = StyleRewriteTestRecordingResponder(respond: { _ in "The bakery opens at 8 AM." })
            let transformer = StyleRewriteTextTransformer(chunkResponderProvider: { _ in responder })
            let request = try XCTUnwrap(StyleRewriteDictationConfiguration.request(
                for: style,
                baseText: "The bakery opens at 7:00 AM, actually I mean 8."
            ))

            let result = await transformer.transform(request)

            XCTAssertEqual(responder.requestedTexts, ["The bakery opens at 7 AM, actually I mean 8."])
            XCTAssertEqual(result.finalText, "The bakery opens at 8:00 AM.")
        }
    }

    func testFailedRewriteKeepsTheDictation() async throws {
        let transformer = StyleRewriteTextTransformer(chunkResponderProvider: { _ in
            StyleRewriteTestChunkResponder(failingChunkIndexes: [0])
        })
        let request = try XCTUnwrap(StyleRewriteDictationConfiguration.request(for: .polished, baseText: "Dinner is at 7:00 PM."))

        let result = await transformer.transform(request)

        XCTAssertEqual(result.finalText, request.baseText)
        XCTAssertFalse(result.applied)
    }
}
