import XCTest
@testable import KeyVoxLocalInference

final class LongDraftReplyWriterTests: XCTestCase {
    private static let source = (1...90).map(Int32.init)

    func testReplyMatchesTokenByTokenWritingWhenPassesRoundDifferently() throws {
        for seed in 0..<600 {
            let model = SyntheticLongReplyModel(seed: seed, source: Self.source, promptTokenCount: [8, 40, 63, 64, 128, 129, 300][seed % 7])
            XCTAssertEqual(try model.draftedReply(), try model.tokenByTokenReply(), "seed \(seed)")
        }
    }

    func testRepeatedSourceIsWrittenInTwoPasses() throws {
        let model = SyntheticLongReplyModel(seed: nil, source: Self.source)

        XCTAssertEqual(try model.draftedReply(), Self.source)
        XCTAssertEqual(model.passCount, 2)
    }

    func testReplyMatchesForEveryTokenLimitAndWithoutSource() throws {
        for limit in 1...Self.source.count {
            let model = SyntheticLongReplyModel(seed: 3, source: Self.source)
            let expected = try model.tokenByTokenReply(maximumTokenCount: limit)
            XCTAssertEqual(try model.draftedReply(maximumTokenCount: limit), expected)
            XCTAssertEqual(try model.draftedReply(draftedFrom: [], maximumTokenCount: limit), expected)
        }
    }

    func testUselessPassesCostABoundedShareOfTheReply() throws {
        for seed in 0..<600 {
            let model = SyntheticLongReplyModel(seed: seed, source: Self.source)
            let reply = try model.draftedReply()
            let passes = (model.passCount - 1) * LongDraftReplyWriter.passEffort
            XCTAssertLessThanOrEqual(
                passes + model.singleTokenCount,
                reply.count + reply.count / 4 + LongDraftReplyWriter.passEffort + 1,
                "seed \(seed)"
            )
        }
    }

    func testRunningOutOfRoomFailsAsTokenByTokenWritingDoes() {
        for positionLimit in [80, 105, 140] {
            let model = SyntheticLongReplyModel(seed: nil, source: Self.source, positionLimit: positionLimit)

            XCTAssertThrowsError(try model.tokenByTokenReply())
            XCTAssertThrowsError(try model.draftedReply())
            XCTAssertLessThanOrEqual(model.highestPosition, positionLimit)
        }
    }

    func testCancellationStopsBeforeTheNextPass() {
        for allowedChecks in 0..<20 {
            let model = SyntheticLongReplyModel(seed: 1, source: Self.source, promptTokenCount: 300)
            let token = LocalInferenceCancellationToken()
            var checks = 0

            XCTAssertThrowsError(try model.draftedReply {
                if checks == allowedChecks { token.cancel() }
                checks += 1
                try token.checkCancellation()
            }) { error in
                XCTAssertEqual(error as? LocalLanguageModelError, .cancelled)
            }
            // A close choice right after a checked prompt pass reads that part of the prompt once more.
            XCTAssertLessThanOrEqual(model.passCount + model.singleTokenCount, allowedChecks + 1)
        }
    }
}

final class RefinedSourceDraftTests: XCTestCase {
    func testPicksOfAnEarlierPassRefineWhatFollowsALeftOutToken() {
        var draft = makeDraft(source: [1, 2, 3, 4, 5, 6])

        draft.note(picks: [2, 2, 3, SyntheticLongReplyModel.otherCase(of: 4), 5])
        draft.record(2)

        XCTAssertEqual(draft.tokens(limit: 9), [3, SyntheticLongReplyModel.otherCase(of: 4), 5, 6])
        XCTAssertTrue(draft.isSettled)
    }

    func testAddedMarkKeepsTheRestAndWaitsForTheNextChoice() {
        var draft = makeDraft(source: [1, 2, 3])

        draft.record(1)
        draft.record(SyntheticLongReplyModel.mark)
        XCTAssertEqual(draft.tokens(limit: 9), [2, 3])
        XCTAssertFalse(draft.isSettled)
        draft.record(2)
        XCTAssertTrue(draft.isSettled)
    }

    func testStopsGuessingAwayFromTheSourceAndFindsItsPlaceAgain() {
        var draft = makeDraft(source: (1...40).map(Int32.init))

        draft.record(30)
        XCTAssertTrue(draft.tokens(limit: 2).isEmpty)
        draft.record(31)
        XCTAssertEqual(draft.tokens(limit: 2), [32, 33])
        draft.record(10)
        draft.record(11)
        XCTAssertEqual(draft.tokens(limit: 2), [12, 13])
        XCTAssertTrue(draft.tokens(limit: -1).isEmpty)
    }

    private func makeDraft(source: [Int32]) -> RefinedSourceDraft {
        RefinedSourceDraft(
            source: source,
            letters: SyntheticLongReplyModel.letters,
            endsReply: { $0 == SyntheticLongReplyModel.endToken }
        )
    }
}
