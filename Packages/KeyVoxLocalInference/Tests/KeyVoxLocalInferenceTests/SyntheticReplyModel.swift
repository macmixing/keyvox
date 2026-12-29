import XCTest
@testable import KeyVoxLocalInference

/// Scores depend on everything read so far. Passes over several tokens nudge the scores and what stays in memory, so
/// close choices flip unless they are made again from memory that was read token by token.
final class SyntheticReplyModel: DraftedReplyRuntime {
    static let endToken: Int32 = 0
    static let batchLimit = 128
    private static let exactPass = 32
    /// A prompt end shorter than this leaves other numbers in memory when guesses share its pass.
    private static let shortPromptEnd = 20

    private let seed: Int?
    private let source: [Int32]
    private let places: [Int32: Int]
    private let positionLimit: Int32
    private let narrowDrift: Float
    private let wideDrift: Float
    private let exactDrift: Float
    private let prompt: [Int32]
    /// What reading up to each position adds up to.
    private var memory: [Reading] = []
    private(set) var passCount = 0
    private(set) var highestPosition: Int32 = 0

    init(
        seed: Int?,
        source: [Int32],
        promptCount: Int = 30,
        positionLimit: Int32 = 1_000,
        narrowDrift: Float = 0.1,
        wideDrift: Float = 0.1,
        exactDrift: Float = 0
    ) {
        self.seed = seed
        self.source = source
        places = Dictionary(uniqueKeysWithValues: source.enumerated().map { ($1, $0) })
        self.positionLimit = positionLimit
        self.narrowDrift = narrowDrift
        self.wideDrift = wideDrift
        self.exactDrift = exactDrift
        prompt = Array(repeating: -1, count: promptCount)
    }

    func reply(
        draftedFrom draftSource: [Int32],
        maximumTokenCount: Int = 200,
        checkCancellation: @escaping () throws -> Void = {}
    ) throws -> [Int32] {
        start()
        return try DraftedReplyWriter(
            runtime: self,
            batchLimit: Self.batchLimit,
            positionLimit: positionLimit,
            maximumTokenCount: maximumTokenCount,
            checkCancellation: checkCancellation
        ).write(prompt: prompt, source: draftSource)
    }

    func tokenByTokenReply(maximumTokenCount: Int = 200) throws -> [Int32] {
        start()
        var reply: [Int32] = []
        var next = Self.endToken
        for index in stride(from: 0, to: prompt.count, by: Self.batchLimit) {
            let part = Array(prompt[index...].prefix(Self.batchLimit))
            next = try read(part, startingAt: Int32(index), scoredCount: 1)[0].token
        }
        while reply.count < maximumTokenCount, !endsReply(next) {
            reply.append(next)
            next = try read([next], startingAt: Int32(prompt.count + reply.count - 1), scoredCount: 1)[0].token
        }
        return reply
    }

    func read(_ tokens: [Int32], startingAt position: Int32, scoredCount: Int) throws -> [DraftedReplyChoice] {
        XCTAssertLessThanOrEqual(tokens.count, Self.batchLimit)
        let passDrift = tokens.count > DraftedReplyWriter.narrowPass ? wideDrift : narrowDrift
        return try read(
            tokens, startingAt: position, scoredCount: scoredCount, drift: tokens.count > 1 ? passDrift : 0
        ).suffix(scoredCount)
    }

    func exactPassLimit(at position: Int32) -> Int { Self.exactPass }

    func readExactly(_ tokens: [Int32], startingAt position: Int32) throws -> [DraftedReplyChoice] {
        XCTAssertLessThanOrEqual(tokens.count, Self.exactPass)
        return try read(tokens, startingAt: position, scoredCount: tokens.count, drift: exactDrift)
    }

    func forget(from position: Int32) {
        memory.removeSubrange(min(Int(position), memory.count)...)
    }

    func endsReply(_ token: Int32) -> Bool { token == Self.endToken }

    func isWord(_ token: Int32) -> Bool { token % 5 != 0 }

    private var promptEndCount: Int { (prompt.count - 1) % Self.batchLimit + 1 }

    private func start() {
        memory = []
        passCount = 0
        highestPosition = 0
    }

    private func read(
        _ tokens: [Int32], startingAt position: Int32, scoredCount: Int, drift: Float
    ) throws -> [DraftedReplyChoice] {
        guard position + Int32(tokens.count) <= positionLimit else {
            throw LocalLanguageModelError.decodeFailed(code: 1)
        }
        XCTAssertEqual(Int(position), memory.count, "tokens must follow what is in memory")
        passCount += 1
        highestPosition = max(highestPosition, position + Int32(tokens.count))
        return tokens.map { token in
            var reading = memory.last ?? Reading(state: UInt64((seed ?? 0) + 1))
            var scores = reading
            if memory.count >= prompt.count {
                reading.state = (reading.state &* 1_099_511_628_211) ^ UInt64(bitPattern: Int64(token))
                reading.drift = max(reading.drift, drift)
                reading.place = places[token].map { $0 + 1 } ?? reading.place
                scores = reading
            } else if scoredCount > 1 {
                // Guesses that share the prompt's pass change its scores, and also its memory if it is short.
                scores.drift = drift
                if promptEndCount < Self.shortPromptEnd { reading.drift = drift }
            }
            memory.append(reading)
            return choice(after: scores)
        }
    }

    /// The next source token usually wins. Seeded places drop, replace or add tokens, some by less than the drift.
    private func choice(after reading: Reading) -> DraftedReplyChoice {
        let place = reading.place
        let following = place < source.count ? source[place] : Self.endToken
        var generator = SyntheticRandom(state: reading.state)
        let other = place + 1 < source.count && generator.next(6) < 3 ? source[place + 1] : Int32(100 + generator.next(20))
        let usualLead: Float = seed == nil ? 2 : [2, 2, 2, 2, 0.5, 0.02, -0.02, -0.1, -0.5, -2][generator.next(10)]
        let lead = usualLead + reading.drift * (generator.next(2) == 0 ? 1 : -1)
        return lead > 0 ? .init(token: following, lead: lead) : .init(token: other, lead: -lead)
    }
}

private struct Reading {
    var state: UInt64
    var drift: Float = 0
    /// Where the source goes on.
    var place = 0
}

private struct SyntheticRandom {
    var state: UInt64

    mutating func next(_ bound: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(bound))
    }
}
