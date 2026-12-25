/// The model calls the long drafting loop needs.
protocol LongDraftReplyRuntime {
    /// Reads `tokens` into the model's memory and scores the last `scoredCount` of them.
    func read(_ tokens: [Int32], startingAt position: Int32, scoredCount: Int) throws
    func forget(from position: Int32)
    /// The model's choice after a token of the last pass that was scored.
    func choice(afterTokenAt index: Int) throws -> LongDraftReplyChoice
    func endsReply(_ token: Int32) -> Bool
    /// The lowercased letters and digits of a token, empty for spaces and punctuation.
    func letters(of token: Int32) -> String
}

struct LongDraftReplyChoice {
    let token: Int32
    /// How far its score is ahead of the next best token.
    let lead: Float
}

/// Writes a reply on the CPU by guessing it from the source text and checking many guesses in one pass.
///
/// From 32 tokens on, Accelerate multiplies whole matrices, and a pass costs about as much as nine single tokens. The
/// reply still has to be the one the model writes token by token. That way rounds its inputs to eight bits, a long pass
/// does not, so a long pass only settles choices with a clear winner. Before a close choice the affected memory is
/// rebuilt token by token, which gives exactly the usual numbers.
struct LongDraftReplyWriter {
    /// The length from which the CPU library hands its matrices to Accelerate.
    static let minimumPassTokenCount = 32
    /// From this length on llama.cpp computes attention in tiles, which rounds differently. A shorter prompt has to be
    /// read alone, because guesses after it could push the pass over this length and change what is stored for it.
    static let minimumSharedPromptTokenCount = 64
    /// Every scored token takes about 1.2 MB, for one score per word of the vocabulary in two buffers.
    static let maximumScoredTokenCount = 64
    /// Measured in single tokens, on an A15 and on an M4 Max.
    static let passEffort = 9

    /// Scores moved by up to 1.1 between the two ways of reading, and a choice never changed with a lead over 0.34.
    private static let clearLead: Float = 0.5
    /// A single token on top of memory from long passes adds its own rounding.
    private static let clearLeadOfSingleToken: Float = 0.75
    /// A close choice makes all long passes before it worthless. This bounds how far a reply can fall behind
    /// token-by-token writing that way, to one pass and a quarter of its length.
    private static let replyTokensPerLostToken = 4

    private let runtime: any LongDraftReplyRuntime
    private let prompt: [Int32]
    private let passTokenLimit: Int
    private let positionLimit: Int
    private let maximumTokenCount: Int
    private let checkCancellation: () throws -> Void

    private var draft: RefinedSourceDraft
    private var reply: [Int32] = []
    /// Length of the leading part of the reply that is in the model's memory.
    private var readCount = 0
    /// Length of the leading part of the reply that was read token by token.
    private var exactCount = 0
    /// Everything read for the reply so far, in single tokens.
    private var effort = 0
    private var isFinished = false

    init(
        runtime: any LongDraftReplyRuntime,
        prompt: [Int32],
        source: [Int32],
        passTokenLimit: Int,
        positionLimit: Int,
        maximumTokenCount: Int,
        checkCancellation: @escaping () throws -> Void
    ) {
        self.runtime = runtime
        self.prompt = prompt
        self.passTokenLimit = passTokenLimit
        self.positionLimit = positionLimit
        self.maximumTokenCount = maximumTokenCount
        self.checkCancellation = checkCancellation
        draft = RefinedSourceDraft(source: source, letters: runtime.letters, endsReply: runtime.endsReply)
    }

    /// Where the last pass over the prompt starts. It has to stay the same with and without drafting.
    private var lastPromptPassStart: Int {
        (prompt.count - 1) / passTokenLimit * passTokenLimit
    }

    /// Whether another long pass is worth its risk. Only what was read token by token is sure to be of use.
    private var canAffordPass: Bool {
        effort - exactCount <= reply.count / Self.replyTokensPerLostToken
    }

    /// Reads the prompt, together with the first guesses if it is long enough.
    mutating func readPrompt() throws {
        for start in stride(from: 0, to: lastPromptPassStart, by: passTokenLimit) {
            try checkCancellation()
            try runtime.read(Array(prompt[start..<start + passTokenLimit]), startingAt: Int32(start), scoredCount: 0)
        }

        try checkCancellation()
        let lastPass = Array(prompt[lastPromptPassStart...])
        let guesses = nextGuesses(after: lastPass.count, at: lastPromptPassStart)
        if lastPass.count >= Self.minimumSharedPromptTokenCount, !guesses.isEmpty {
            try settle(guesses, after: lastPass, at: lastPromptPassStart)
        } else {
            append(try choiceFromExactMemory())
        }
    }

    mutating func writeReply() throws -> [Int32] {
        while !isFinished {
            try checkCancellation()
            guard canAffordPass else {
                append(try choiceFromExactMemory())
                continue
            }

            let unread = Array(reply[readCount...])
            let position = prompt.count + readCount
            let guesses = draft.isSettled ? nextGuesses(after: unread.count, at: position) : []
            if unread.count + guesses.count > Self.passEffort,
               position + Self.minimumPassTokenCount <= positionLimit,
               Self.minimumPassTokenCount <= passTokenLimit {
                effort += Self.passEffort
                try settle(guesses, after: unread, at: position)
            } else if exactCount == readCount {
                append(try choiceFromExactMemory())
            } else {
                try writeSingleToken()
            }
        }
        return reply
    }

    private func nextGuesses(after tokenCount: Int, at position: Int) -> [Int32] {
        draft.tokens(limit: min(
            Self.maximumScoredTokenCount - 1,
            passTokenLimit - tokenCount,
            positionLimit - position - tokenCount,
            maximumTokenCount - reply.count - 1
        ))
    }

    /// Reads `tokens` and `guesses` in one pass and keeps what the model would have written itself.
    private mutating func settle(_ guesses: [Int32], after tokens: [Int32], at position: Int) throws {
        var pass = tokens + guesses
        if let last = pass.last, pass.count < Self.minimumPassTokenCount {
            pass += Array(repeating: last, count: Self.minimumPassTokenCount - pass.count)
        }
        try runtime.read(
            pass,
            startingAt: Int32(position),
            scoredCount: max(pass.count - tokens.count + 1, Self.minimumPassTokenCount)
        )

        let choices = try (0...guesses.count).map { try runtime.choice(afterTokenAt: tokens.count - 1 + $0) }
        draft.note(picks: choices.map(\.token))
        readCount = reply.count
        var isMemoryFromPass = true
        for (index, choice) in choices.enumerated() {
            if choice.lead >= Self.clearLead {
                append(choice.token)
            } else {
                append(try choiceFromExactMemory())
                isMemoryFromPass = false
            }
            guard !isFinished, index < guesses.count, reply.last == guesses[index] else { break }
            if isMemoryFromPass {
                readCount += 1
            }
        }
        runtime.forget(from: Int32(prompt.count + readCount))
    }

    private mutating func writeSingleToken() throws {
        try readReplyTokenByToken(from: readCount)
        let choice = try runtime.choice(afterTokenAt: 0)
        append(choice.lead >= Self.clearLeadOfSingleToken ? choice.token : try choiceFromExactMemory())
    }

    private mutating func choiceFromExactMemory() throws -> Int32 {
        guard !reply.isEmpty else {
            let lastPass = Array(prompt[lastPromptPassStart...])
            runtime.forget(from: Int32(lastPromptPassStart))
            effort += Self.passEffort
            try runtime.read(lastPass, startingAt: Int32(lastPromptPassStart), scoredCount: 1)
            return try runtime.choice(afterTokenAt: lastPass.count - 1).token
        }

        runtime.forget(from: Int32(prompt.count + exactCount))
        try readReplyTokenByToken(from: exactCount)
        exactCount = reply.count
        return try runtime.choice(afterTokenAt: 0).token
    }

    private mutating func readReplyTokenByToken(from start: Int) throws {
        effort += reply.count - start
        for index in start..<reply.count {
            try checkCancellation()
            let isLast = index == reply.count - 1
            try runtime.read([reply[index]], startingAt: Int32(prompt.count + index), scoredCount: isLast ? 1 : 0)
        }
        readCount = reply.count
    }

    private mutating func append(_ token: Int32) {
        guard !runtime.endsReply(token) else {
            isFinished = true
            return
        }
        reply.append(token)
        draft.record(token)
        isFinished = reply.count >= maximumTokenCount
    }
}
