/// The model calls the drafting loop needs.
protocol DraftedReplyRuntime {
    /// How many tokens `readExactly` accepts at once.
    var exactPassTokenCount: Int { get }
    /// Reads `tokens` into the model's memory. Choices are only available for the tokens that ask for scores.
    func read(_ tokens: [Int32], startingAt position: Int32, scores: DraftedReplyScores) throws
    /// Leaves the memory exactly as reading `tokens` one at a time would, without scores.
    func readExactly(_ tokens: [Int32], startingAt position: Int32) throws
    func forget(from position: Int32)
    /// The model's choice after the last token read.
    func choice() -> Int32
    /// The choice after one token of the last pass, or nil when another token comes too close to be sure.
    func clearChoice(row: Int) -> Int32?
    func endsReply(_ token: Int32) -> Bool
}

enum DraftedReplyScores {
    case lastToken
    case everyToken
}

/// Writes a reply faster by guessing its next tokens from the source text and checking several guesses in one pass.
///
/// The reply has to be the one the model writes token by token. A pass over several tokens rounds differently, and
/// what it leaves in the model's memory carries that rounding on, so it only settles choices with a clear winner.
/// Before a close choice the affected memory is rebuilt with exact reads, which give the usual numbers.
struct DraftedReplyWriter {
    /// From four tokens on the GPU library unpacks some of the model's weights with a half-precision step that one
    /// token at a time does not use, which moves the scores several times further.
    static let maximumPassTokenCount = 3

    let runtime: any DraftedReplyRuntime
    let startPosition: Int32
    let positionLimit: Int32
    let maximumTokenCount: Int
    let checkCancellation: () throws -> Void

    /// Expects the prompt to have been read just before, with scores for its last token.
    func write(source: [Int32]) throws -> [Int32] {
        var draft = SourceTextDraft(source: source)
        var reply: [Int32] = []
        // Length of the leading part of the reply whose memory is exactly what token by token reading leaves.
        var exactCount = 0

        func choiceFromExactMemory() throws -> Int32 {
            runtime.forget(from: startPosition + Int32(exactCount))
            while exactCount < reply.count - 1 {
                try checkCancellation()
                let tokens = Array(reply[exactCount..<(reply.count - 1)].prefix(runtime.exactPassTokenCount))
                try runtime.readExactly(tokens, startingAt: startPosition + Int32(exactCount))
                exactCount += tokens.count
            }
            try checkCancellation()
            try runtime.read([reply[exactCount]], startingAt: startPosition + Int32(exactCount), scores: .lastToken)
            exactCount += 1
            return runtime.choice()
        }

        try checkCancellation()
        var next = runtime.choice()
        while reply.count < maximumTokenCount, !runtime.endsReply(next) {
            try checkCancellation()
            let position = startPosition + Int32(reply.count)
            reply.append(next)
            draft.record(next)

            let guesses = draft.tokens(limit: min(
                Self.maximumPassTokenCount - 1,
                Int(positionLimit - position) - 1,
                maximumTokenCount - reply.count
            ))
            if guesses.isEmpty, exactCount == reply.count - 1 {
                next = try choiceFromExactMemory()
                continue
            }

            try runtime.read([next] + guesses, startingAt: position, scores: .everyToken)
            var row = 0
            var choice = runtime.clearChoice(row: row)
            for guess in guesses {
                guard choice == guess, !runtime.endsReply(guess) else { break }
                reply.append(guess)
                draft.record(guess)
                row += 1
                choice = runtime.clearChoice(row: row)
            }
            if let choice {
                runtime.forget(from: position + Int32(row) + 1)
                next = choice
            } else {
                next = try choiceFromExactMemory()
            }
        }
        return reply
    }
}
