import XCTest
@testable import KeyVoxLocalInference

final class DraftedReplyWriterTests: XCTestCase {
    private static let source = (1...90).map(Int32.init)

    func testReplyMatchesTokenByTokenWritingWhenPassesRoundDifferently() throws {
        for seed in 0..<100 {
            // Prompts too short to share a pass, ordinary ones, and ones longer than a batch.
            let model = SyntheticReplyModel(
                seed: seed, source: Self.source, promptCount: [5, 30, 120, SyntheticReplyModel.batchLimit + 7][seed % 4]
            )
            XCTAssertEqual(try model.reply(draftedFrom: Self.source), try model.tokenByTokenReply(), "seed \(seed)")
        }
    }

    func testGuessesThatNeverMatchDoNotChangeTheReply() throws {
        for seed in 0..<15 {
            let model = SyntheticReplyModel(seed: seed, source: Self.source)
            let expected = try model.tokenByTokenReply()
            for unrelated in [[], Self.source.reversed(), Self.source.map { $0 + 500 }] {
                XCTAssertEqual(try model.reply(draftedFrom: unrelated), expected, "seed \(seed)")
            }
        }
    }

    func testRepeatedSourceIsWrittenInAFewPasses() throws {
        let model = SyntheticReplyModel(seed: nil, source: Self.source)

        XCTAssertEqual(try model.reply(draftedFrom: Self.source), Self.source)
        XCTAssertLessThanOrEqual(model.passCount, Self.source.count / DraftedReplyWriter.widestPass + 1)
    }

    func testReplyMatchesForEveryTokenLimit() throws {
        for (seed, limit) in (0..<2).flatMap({ seed in (1...Self.source.count).map { (seed, $0) } }) {
            let model = SyntheticReplyModel(seed: seed, source: Self.source)
            XCTAssertEqual(
                try model.reply(draftedFrom: Self.source, maximumTokenCount: limit),
                try model.tokenByTokenReply(maximumTokenCount: limit)
            )
        }
    }

    func testRunningOutOfRoomFailsAsTokenByTokenWritingDoes() {
        let model = SyntheticReplyModel(seed: nil, source: Self.source, positionLimit: 60)

        XCTAssertThrowsError(try model.tokenByTokenReply())
        XCTAssertThrowsError(try model.reply(draftedFrom: Self.source))
        XCTAssertLessThanOrEqual(model.highestPosition, 60)
    }

    func testCancellationStopsBeforeTheNextPass() throws {
        let model = SyntheticReplyModel(seed: 7, source: Self.source)
        _ = try model.reply(draftedFrom: Self.source, maximumTokenCount: 40)
        for allowedChecks in 0..<model.passCount {
            let token = LocalInferenceCancellationToken()
            var checks = 0
            XCTAssertThrowsError(try model.reply(draftedFrom: Self.source, maximumTokenCount: 40) {
                if checks == allowedChecks { token.cancel() }
                checks += 1
                try token.checkCancellation()
            }) { error in
                XCTAssertEqual(error as? LocalLanguageModelError, .cancelled)
            }
            XCTAssertLessThanOrEqual(model.passCount, allowedChecks + 1)
        }
    }
}
