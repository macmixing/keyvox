import XCTest
@testable import KeyVoxLocalInference

final class GuessedReplyWriterTests: XCTestCase {
    private static let source = (1...90).map(Int32.init)

    func testReplyMatchesTokenByTokenWriting() throws {
        for seed in 0..<100 {
            for passTokenLimit in [1, 3, 512] {
                let model = SyntheticGuessedReplyModel(source: Self.source, seed: seed)

                XCTAssertEqual(
                    try model.guessedReply(from: Self.source, passTokenLimit: passTokenLimit),
                    try model.tokenByTokenReply(),
                    "seed \(seed)"
                )
                XCTAssertLessThanOrEqual(model.widestPass, passTokenLimit)
            }
        }
    }

    func testReplyMatchesForEveryTokenLimitAndWithoutSource() throws {
        for limit in 1...Self.source.count {
            let model = SyntheticGuessedReplyModel(source: Self.source, seed: 3)
            let expected = try model.tokenByTokenReply(maximumTokenCount: limit)

            XCTAssertEqual(try model.guessedReply(from: Self.source, maximumTokenCount: limit), expected)
            XCTAssertEqual(try model.guessedReply(from: [], maximumTokenCount: limit), expected)
        }
    }

    func testRepeatedSourceIsWrittenInWidestPasses() throws {
        let model = SyntheticGuessedReplyModel(source: Self.source, seed: nil)

        XCTAssertEqual(try model.guessedReply(from: Self.source), Self.source)
        XCTAssertEqual(model.widestPass, GuessedReplyWriter.maximumPassTokenCount)
        XCTAssertEqual(model.passCount, (Self.source.count - 1) / GuessedReplyWriter.maximumPassTokenCount + 1)
    }

    func testGuessingGoesOnAfterTheReplyDepartsFromTheSource() throws {
        let model = SyntheticGuessedReplyModel(source: Self.source, seed: nil)
        // The reply leaves out a few tokens, replaces one, and skips a long stretch.
        let spoken = Self.source.flatMap { token -> [Int32] in
            switch token {
            case 10, 25, 70: [token, 500, 501]
            case 40: [502]
            case 55: [token] + (510..<530)
            default: [token]
            }
        }

        XCTAssertEqual(try model.guessedReply(from: spoken), Self.source)
        XCTAssertLessThanOrEqual(model.passCount, 10)
    }

    func testPassesShrinkWhileGuessesFail() throws {
        let model = SyntheticGuessedReplyModel(source: Self.source, seed: nil)
        // Every other token is wrong, so a guess never holds.
        let misleading = Self.source.flatMap { [$0, 500] as [Int32] }

        XCTAssertEqual(try model.guessedReply(from: misleading), Self.source)
        XCTAssertLessThanOrEqual(model.readTokenCount, GuessedReplyWriter.maximumPassTokenCount + 2 * Self.source.count)
    }

    func testRunningOutOfRoomFailsAsTokenByTokenWritingDoes() {
        for positionLimit: Int32 in [71, 80, 105, 140] {
            let model = SyntheticGuessedReplyModel(source: Self.source, seed: nil, positionLimit: positionLimit)

            XCTAssertThrowsError(try model.tokenByTokenReply())
            XCTAssertThrowsError(try model.guessedReply(from: Self.source))
            XCTAssertEqual(model.highestPosition, positionLimit)
        }
    }
}

/// Mostly repeats its source. Seeded places leave out, replace or add tokens, depending on everything written so far.
private final class SyntheticGuessedReplyModel {
    private static let endToken: Int32 = 0
    private static let startPosition: Int32 = 70

    private let source: [Int32]
    private let seed: Int?
    private let positionLimit: Int32
    private var memory: [Int32] = []
    private(set) var passCount = 0
    private(set) var widestPass = 0
    private(set) var readTokenCount = 0
    private(set) var highestPosition: Int32 = 0

    init(source: [Int32], seed: Int?, positionLimit: Int32 = 1_000) {
        self.source = source
        self.seed = seed
        self.positionLimit = positionLimit
    }

    func guessedReply(
        from guessSource: [Int32],
        passTokenLimit: Int = 512,
        maximumTokenCount: Int = 300
    ) throws -> [Int32] {
        memory = []
        return try GuessedReplyWriter(
            startPosition: Self.startPosition,
            positionLimit: positionLimit,
            passTokenLimit: passTokenLimit,
            maximumTokenCount: maximumTokenCount,
            endsReply: { $0 == Self.endToken },
            read: read,
            forget: { self.memory.removeSubrange(Int($0 - Self.startPosition)...) }
        ).write(firstToken: next(after: []), source: guessSource)
    }

    func tokenByTokenReply(maximumTokenCount: Int = 300) throws -> [Int32] {
        memory = []
        var token = next(after: [])
        while memory.count < maximumTokenCount, token != Self.endToken {
            token = try read([token], at: Self.startPosition + Int32(memory.count))[0]
        }
        return memory
    }

    private func read(_ tokens: [Int32], at position: Int32) throws -> [Int32] {
        XCTAssertEqual(position, Self.startPosition + Int32(memory.count), "tokens must follow what is in memory")
        let end = position + Int32(tokens.count)
        guard end <= positionLimit else { throw LocalLanguageModelError.decodeFailed(code: 1) }
        passCount += 1
        widestPass = max(widestPass, tokens.count)
        readTokenCount += tokens.count
        highestPosition = max(highestPosition, end)
        return tokens.map {
            memory.append($0)
            return next(after: memory)
        }
    }

    private func next(after reply: [Int32]) -> Int32 {
        let place = reply.last { source.contains($0) }.flatMap(source.firstIndex).map { $0 + 1 } ?? 0
        let following = place < source.count ? source[place] : Self.endToken
        guard let seed else { return following }

        let mixed = reply.reduce(UInt64(seed) &+ 1) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        let roll = Int((mixed >> 32) % 100)
        // Seeds differ in how often the reply departs from the source.
        guard roll < seed % 50 else { return following }
        let leftOut = place + 1 < source.count ? source[place + 1] : Self.endToken
        return [leftOut, 900 + Int32(roll), following == Self.endToken ? leftOut : 901, Int32(1 + roll)][roll % 4]
    }
}
