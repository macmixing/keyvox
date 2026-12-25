import XCTest
@testable import KeyVoxLocalInference

/// Scores depend on everything read so far. Long passes nudge the scores and what stays in memory of the reply, so
/// close choices flip unless they are made again from memory that was read token by token.
final class SyntheticLongReplyModel: LongDraftReplyRuntime {
    static let endToken: Int32 = 0
    static let mark: Int32 = 900
    private static let passTokenLimit = 128
    private static let passDrift: Float = 0.3
    /// What a short prompt picks up when it is read together with guesses.
    private static let promptDrift: Float = 0.02
    private static let otherCaseOffset: Int32 = 1_000
    private static let promptToken: Int32 = -2

    private let seed: Int?
    private let source: [Int32]
    private let promptTokenCount: Int
    private let positionLimit: Int
    private var memory: [(token: Int32, drift: Float)] = []
    private var choices: [Int: LongDraftReplyChoice] = [:]
    /// Passes over several tokens.
    private(set) var passCount = 0
    private(set) var singleTokenCount = 0
    private(set) var highestPosition = 0

    init(seed: Int?, source: [Int32], promptTokenCount: Int = 70, positionLimit: Int = 1_000) {
        self.seed = seed
        self.source = source
        self.promptTokenCount = promptTokenCount
        self.positionLimit = positionLimit
    }

    static func otherCase(of token: Int32) -> Int32 {
        token + otherCaseOffset
    }

    static func letters(of token: Int32) -> String {
        token == mark ? "" : String(token % otherCaseOffset)
    }

    func draftedReply(
        draftedFrom draftSource: [Int32]? = nil,
        maximumTokenCount: Int = 300,
        checkCancellation: @escaping () throws -> Void = {}
    ) throws -> [Int32] {
        memory = []
        passCount = 0
        singleTokenCount = 0
        highestPosition = 0
        var writer = LongDraftReplyWriter(
            runtime: self,
            prompt: Array(repeating: Self.promptToken, count: promptTokenCount),
            source: draftSource ?? source,
            passTokenLimit: Self.passTokenLimit,
            positionLimit: positionLimit,
            maximumTokenCount: maximumTokenCount,
            checkCancellation: checkCancellation
        )
        try writer.readPrompt()
        return try writer.writeReply()
    }

    func tokenByTokenReply(maximumTokenCount: Int = 300) throws -> [Int32] {
        var reply: [Int32] = []
        while reply.count < maximumTokenCount {
            let next = choice(after: reply, nudge: 0).token
            guard !endsReply(next) else { break }
            reply.append(next)
            guard promptTokenCount + reply.count <= positionLimit else { throw LocalLanguageModelError.decodeFailed(code: 1) }
        }
        return reply
    }

    func read(_ tokens: [Int32], startingAt position: Int32, scoredCount: Int) throws {
        let start = Int(position), end = start + tokens.count
        guard end <= positionLimit else { throw LocalLanguageModelError.decodeFailed(code: 1) }
        XCTAssertEqual(start, memory.count, "tokens must follow what is in memory")
        XCTAssertLessThanOrEqual(tokens.count, Self.passTokenLimit)
        if start < promptTokenCount {
            XCTAssertEqual(start % Self.passTokenLimit, 0, "the prompt must be read in the same passes as always")
            XCTAssertGreaterThanOrEqual(end, min(start + Self.passTokenLimit, promptTokenCount))
        } else {
            XCTAssertTrue(tokens.count == 1 || tokens.count >= LongDraftReplyWriter.minimumPassTokenCount)
        }
        highestPosition = max(highestPosition, end)
        if tokens.count == 1 { singleTokenCount += 1 } else { passCount += 1 }

        choices = [:]
        let isShortPrompt = promptTokenCount - start < LongDraftReplyWriter.minimumSharedPromptTokenCount
        for (index, token) in tokens.enumerated() {
            if memory.count < promptTokenCount {
                memory.append((token, isShortPrompt && end > promptTokenCount ? Self.promptDrift : 0))
            } else {
                memory.append((token, tokens.count > 1 ? Self.passDrift : 0))
            }
            guard index >= tokens.count - scoredCount, memory.count >= promptTokenCount else { continue }
            let isScoredTogether = scoredCount >= LongDraftReplyWriter.minimumPassTokenCount
            let drift = memory.map(\.drift).max() ?? 0
            choices[index] = choice(
                after: memory.dropFirst(promptTokenCount).map(\.token),
                nudge: isScoredTogether ? Self.passDrift : drift
            )
        }
    }

    func forget(from position: Int32) {
        memory.removeSubrange(min(Int(position), memory.count)...)
    }

    func choice(afterTokenAt index: Int) throws -> LongDraftReplyChoice {
        try XCTUnwrap(choices[index], "only scored tokens have a choice")
    }

    func endsReply(_ token: Int32) -> Bool {
        token == Self.endToken
    }

    func letters(of token: Int32) -> String {
        Self.letters(of: token)
    }

    /// The next source token usually wins. Seeded places drop, replace or add tokens, some by less than the nudge.
    private func choice(after reply: [Int32], nudge: Float) -> LongDraftReplyChoice {
        let place = reply.last { $0 != Self.mark && source.contains($0 % Self.otherCaseOffset) }
            .flatMap { source.firstIndex(of: $0 % Self.otherCaseOffset) }
            .map { $0 + 1 } ?? 0
        let following = place < source.count ? source[place] : Self.endToken
        guard let seed else { return LongDraftReplyChoice(token: following, lead: 10) }

        var generator = SyntheticRandom(state: reply.reduce(UInt64(seed) &+ 1) {
            ($0 &* 1_099_511_628_211) ^ UInt64(bitPattern: Int64($1))
        })
        let other = [
            place + 1 < source.count ? source[place + 1] : Self.endToken,
            following == Self.endToken ? Self.mark : Self.otherCase(of: following),
            Self.mark,
            Int32(100 + generator.next(20))
        ][generator.next(4)]
        // Seeds differ in how often the reply departs from the source and how close those choices are.
        let isPlain = generator.next(20) >= seed % 20
        let lead: Float = isPlain ? 10 : [3, 1, 0.2, 0.01, -0.01, -0.2, -1, -3][generator.next(8)]
        let nudged = lead + (generator.next(2) == 0 ? nudge : -nudge)
        return LongDraftReplyChoice(token: nudged >= 0 ? following : other, lead: abs(nudged))
    }
}
