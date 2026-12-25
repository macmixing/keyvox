import XCTest
@testable import KeyVoxLocalInference

final class DraftedReplyWriterTests: XCTestCase {
    private static let source = (1...60).map(Int32.init)

    func testReplyMatchesTokenByTokenWritingWhenPassesRoundDifferently() throws {
        for seed in 0..<400 {
            let model = SyntheticReplyModel(seed: seed, source: Self.source)
            XCTAssertEqual(
                try model.writer().write(source: Self.source),
                try model.tokenByTokenReply(maximumTokenCount: SyntheticReplyModel.maximumTokenCount),
                "seed \(seed)"
            )
        }
    }

    func testRepeatedSourceNeedsFewerPassesThanTokens() throws {
        let model = SyntheticReplyModel(seed: nil, source: Self.source)

        let reply = try model.writer().write(source: Self.source)

        XCTAssertEqual(reply, Self.source)
        XCTAssertLessThanOrEqual(
            model.passCount,
            (reply.count + DraftedReplyWriter.maximumPassTokenCount - 1) / DraftedReplyWriter.maximumPassTokenCount
        )
    }

    func testReplyMatchesForEveryTokenLimitAndWithoutSource() throws {
        for limit in 1...Self.source.count {
            let model = SyntheticReplyModel(seed: 3, source: Self.source)
            let expected = try model.tokenByTokenReply(maximumTokenCount: limit)
            XCTAssertEqual(try model.writer(maximumTokenCount: limit).write(source: Self.source), expected)
            XCTAssertEqual(try model.writer(maximumTokenCount: limit).write(source: []), expected)
        }
    }

    func testRunningOutOfRoomFailsAsTokenByTokenWritingDoes() {
        let model = SyntheticReplyModel(seed: nil, source: Self.source, positionLimit: 30)

        XCTAssertThrowsError(try model.tokenByTokenReply(maximumTokenCount: 100))
        XCTAssertThrowsError(try model.writer().write(source: Self.source))
        XCTAssertLessThanOrEqual(model.highestPosition, 30)
    }

    func testCancellationStopsBeforeTheNextPass() {
        for allowedChecks in 0..<8 {
            let model = SyntheticReplyModel(seed: nil, source: Self.source)
            let token = LocalInferenceCancellationToken()
            var checks = 0
            let writer = model.writer {
                if checks == allowedChecks { token.cancel() }
                checks += 1
                try token.checkCancellation()
            }

            XCTAssertThrowsError(try writer.write(source: Self.source)) { error in
                XCTAssertEqual(error as? LocalLanguageModelError, .cancelled)
            }
            XCTAssertLessThanOrEqual(model.passCount, allowedChecks)
        }
    }
}

final class DraftingSupportTests: XCTestCase {
    func testDraftingNeedsAllLayersInOnePlaceAndRoomForAPass() {
        let shortPass = DraftedReplyWriter.maximumPassTokenCount
        let longPass = LongDraftReplyWriter.minimumPassTokenCount

        XCTAssertEqual(drafting(gpuLayerCount: 12, batchTokenCount: longPass), .none)
        XCTAssertEqual(drafting(gpuLayerCount: -1, batchTokenCount: shortPass - 1), .none)
        XCTAssertEqual(drafting(gpuLayerCount: 0, batchTokenCount: longPass - 1), .none)
        #if arch(arm64)
        XCTAssertEqual(drafting(gpuLayerCount: -1, batchTokenCount: shortPass), .shortPasses)
        XCTAssertEqual(drafting(gpuLayerCount: 0, batchTokenCount: longPass), .longPasses)
        #else
        XCTAssertEqual(drafting(gpuLayerCount: -1, batchTokenCount: shortPass), .none)
        XCTAssertEqual(drafting(gpuLayerCount: 0, batchTokenCount: longPass), .none)
        #endif
    }

    private func drafting(gpuLayerCount: Int32, batchTokenCount: Int) -> ReplyDrafting {
        LlamaLocalLanguageModel.drafting(
            configuration: LocalLanguageModelConfiguration(contextTokenLimit: 512, batchTokenCount: batchTokenCount),
            gpuLayerCount: gpuLayerCount
        )
    }
}

final class SourceTextDraftTests: XCTestCase {
    func testFollowsSourceAcrossLeftOutAndAddedTokens() {
        var draft = SourceTextDraft(source: [1, 2, 3, 4, 5, 6])

        draft.record(1)
        XCTAssertEqual(Array(draft.tokens(limit: 2)), [2, 3])
        draft.record(3)
        XCTAssertEqual(Array(draft.tokens(limit: 9)), [4, 5, 6])
        draft.record(90)
        XCTAssertTrue(draft.tokens(limit: 9).isEmpty)
        draft.record(5)
        XCTAssertEqual(Array(draft.tokens(limit: 9)), [6])
        draft.record(6)
        XCTAssertTrue(draft.tokens(limit: 9).isEmpty)
        XCTAssertTrue(draft.tokens(limit: -1).isEmpty)
    }

    func testFindsItsPlaceAgainAfterTheReplyMoves() {
        let source = (1...40).map(Int32.init)
        var draft = SourceTextDraft(source: source)

        draft.record(30)
        XCTAssertTrue(draft.tokens(limit: 2).isEmpty)
        draft.record(31)
        XCTAssertEqual(Array(draft.tokens(limit: 2)), [32, 33])
        draft.record(10)
        draft.record(11)
        XCTAssertEqual(Array(draft.tokens(limit: 2)), [12, 13])
    }

    func testEmptySourceNeverGuesses() {
        var draft = SourceTextDraft(source: [])

        draft.record(1)
        draft.record(1)
        XCTAssertTrue(draft.tokens(limit: 9).isEmpty)
    }
}

/// Scores depend on everything read so far. Passes over several tokens nudge the scores and what stays in memory,
/// so close choices flip unless they are made again from memory that was read token by token.
private final class SyntheticReplyModel: DraftedReplyRuntime {
    static let maximumTokenCount = 200
    private static let endToken: Int32 = 0
    private static let passDrift = 0.01
    private static let clearLead = 0.05
    private static let startPosition: Int32 = 10

    private let seed: Int?
    private let source: [Int32]
    private let positionLimit: Int32
    private var memory: [(token: Int32, drift: Double)] = []
    private var rows: [[(token: Int32, score: Double)]] = []
    private(set) var passCount = 0
    private(set) var highestPosition: Int32 = 0

    init(seed: Int?, source: [Int32], positionLimit: Int32 = 1_000) {
        self.seed = seed
        self.source = source
        self.positionLimit = positionLimit
    }

    func writer(
        maximumTokenCount: Int = maximumTokenCount,
        checkCancellation: @escaping () throws -> Void = {}
    ) -> DraftedReplyWriter {
        start()
        return DraftedReplyWriter(
            runtime: self,
            startPosition: Self.startPosition,
            positionLimit: positionLimit,
            maximumTokenCount: maximumTokenCount,
            checkCancellation: checkCancellation
        )
    }

    func tokenByTokenReply(maximumTokenCount: Int) throws -> [Int32] {
        start()
        var reply: [Int32] = []
        while reply.count < maximumTokenCount, !endsReply(choice()) {
            reply.append(choice())
            try read([reply[reply.count - 1]], startingAt: Self.startPosition + Int32(reply.count) - 1, scores: .lastToken)
        }
        return reply
    }

    func read(_ tokens: [Int32], startingAt position: Int32, scores: DraftedReplyScores) throws {
        guard position + Int32(tokens.count) <= positionLimit else {
            throw LocalLanguageModelError.decodeFailed(code: 1)
        }
        XCTAssertEqual(Int(position - Self.startPosition), memory.count, "tokens must follow what is in memory")
        passCount += 1
        highestPosition = max(highestPosition, position + Int32(tokens.count))
        rows = []
        for token in tokens {
            memory.append((token, tokens.count > 1 ? Self.passDrift : 0))
            rows.append(scoreRow())
        }
        if scores == .none { rows = [] }
    }

    func forget(from position: Int32) {
        memory.removeSubrange(min(Int(position - Self.startPosition), memory.count)...)
    }

    func choice() -> Int32 {
        rows[rows.count - 1].max { $0.score < $1.score }!.token
    }

    func clearChoice(row: Int) -> Int32? {
        let ranked = rows[row].sorted { $0.score > $1.score }
        return ranked[0].score - ranked[1].score >= Self.clearLead ? ranked[0].token : nil
    }

    func endsReply(_ token: Int32) -> Bool {
        token == Self.endToken
    }

    private func start() {
        memory = []
        rows = [scoreRow()]
        passCount = 0
        highestPosition = 0
    }

    /// The next source token usually wins. Seeded places drop, replace or add tokens, some by less than the drift.
    private func scoreRow() -> [(token: Int32, score: Double)] {
        let written = memory.map(\.token)
        let place = written.last(where: source.contains).flatMap(source.firstIndex).map { $0 + 1 } ?? 0
        let following = place < source.count ? source[place] : Self.endToken
        guard let seed else { return [(following, 2), (Self.endToken - 1, 0)] }

        var generator = SyntheticRandom(state: written.reduce(UInt64(seed) &+ 1) { ($0 &* 1_099_511_628_211) ^ UInt64(bitPattern: Int64($1)) })
        let other = place + 1 < source.count && generator.next(6) < 3 ? source[place + 1] : Int32(100 + generator.next(20))
        let lead = [2, 2, 2, 2, 0.5, 0.004, -0.004, -0.02, -0.5, -2][generator.next(10)]
        let drift = memory.isEmpty ? 0 : memory.map(\.drift).max()!
        let nudge = drift * (generator.next(2) == 0 ? 1 : -1)
        return [(following, lead + nudge), (other, 0)]
    }
}
