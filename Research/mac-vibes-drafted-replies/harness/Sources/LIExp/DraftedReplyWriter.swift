/// The model calls the drafting loop needs.
protocol DraftedReplyRuntime {
    /// Reads `tokens` in one pass and returns, for each of the last `scoredCount`, the best next token and its lead.
    func read(_ tokens: [Int32], startingAt position: Int32, scoredCount: Int) throws -> [DraftedReplyChoice]
    /// The same for every token, with exactly the numbers that reading them one at a time gives.
    func readExactly(_ tokens: [Int32], startingAt position: Int32) throws -> [DraftedReplyChoice]
    func forget(from position: Int32)
    func endsReply(_ token: Int32) -> Bool
    func isWord(_ token: Int32) -> Bool
}

struct DraftedReplyChoice {
    var token: Int32
    var lead: Float
}

/// Writes a reply that mostly repeats a source text by guessing all of it and checking the guess in a few wide passes.
///
/// A wide pass rounds differently from one token at a time, so it only settles choices with a clear lead.
/// Close choices are made again at the end, from memory that holds the usual numbers.
struct DraftedReplyWriter {
    /// Bounds the memory for scores, 0.6 MB a token.
    nonisolated(unsafe) static var widestPass = 64
    /// The widest pass that still uses the GPU library's cheaper kernels for few tokens.
    static let narrowPass = 8
    nonisolated(unsafe) static var clearLead: Float = 0.3
    /// Shorter passes use other kernels, so a shorter prompt part cannot share its pass with guesses.
    static let smallestWidePart = 20
    static let exactPass = 32
    nonisolated(unsafe) static var stats = (passes: 0, exactTokens: 0, wrongTies: 0, ties: 0)

    nonisolated(unsafe) static var leads: [Int: Float] = [:]
    nonisolated(unsafe) static var wrongLeads: [Float] = []
    nonisolated(unsafe) static var trace: (([Int32], Int, Int32, [Int32]) -> Void)?

    let runtime: any DraftedReplyRuntime
    let batchLimit: Int
    let positionLimit: Int32
    let maximumTokenCount: Int
    let sharesPromptPass: Bool
    let checkCancellation: () throws -> Void

    /// `prompt` is what is left to read of the prompt, `promptPosition` where it starts.
    func write(prompt: [Int32], startingAt promptPosition: Int32, source: [Int32]) throws -> [Int32] {
        let start = promptPosition + Int32(prompt.count)
        var pending = prompt
        while pending.count > batchLimit {
            try checkCancellation()
            _ = try runtime.read(Array(pending.prefix(batchLimit)), startingAt: start - Int32(pending.count), scoredCount: 0)
            pending.removeFirst(batchLimit)
        }

        var reply: [Int32] = []
        var draft = SourceTextDraft(source: source, isWord: runtime.isWord)
        var exactCount = 0
        var closeChoices: [Int] = []
        Self.leads = [:]

        // The first pass reads the prompt's end together with the first guesses.
        let promptEnd = pending
        let promptEndPosition = start - Int32(promptEnd.count)
        var width = !sharesPromptPass ? 0 : min(Self.widestPass, batchLimit - promptEnd.count)
        while true {
            try checkCancellation()
            let position = start + Int32(reply.count) - Int32(pending.count)
            let room = min(width, Int(positionLimit - position) - pending.count, maximumTokenCount - reply.count)
            let guesses = draft.guesses(limit: room)
            var choices = try runtime.read(pending + guesses.map(\.token), startingAt: position, scoredCount: guesses.count + 1)
            Self.stats.passes += 1
            if reply.isEmpty, !guesses.isEmpty, choices[0].lead < Self.clearLead {
                runtime.forget(from: promptEndPosition)
                choices[0] = try runtime.read(promptEnd, startingAt: promptEndPosition, scoredCount: 1)[0]
                choices.removeSubrange(1...)
            }

            var accepted = 0
            while true {
                let choice = choices[accepted]
                if choice.lead < Self.clearLead, !reply.isEmpty || accepted > 0 { closeChoices.append(reply.count + accepted); Self.leads[reply.count + accepted] = choice.lead }
                guard accepted < choices.count - 1, choice.token == guesses[accepted].token, !runtime.endsReply(choice.token) else { break }
                accepted += 1
            }
            var next = choices[accepted].token
            for guess in guesses[..<accepted] {
                reply.append(guess.token)
                draft.record(guess.token)
            }
            for (choice, guess) in zip(choices, guesses).dropFirst(accepted) where !runtime.endsReply(choice.token) {
                draft.learn(choice.token, inPlaceOf: guess)
            }

            if runtime.endsReply(next) || reply.count >= maximumTokenCount {
                guard let (index, token) = try firstWrongChoice(
                    in: reply + [next], among: closeChoices, start: start, exactCount: &exactCount
                ) else { return Array(reply.prefix(maximumTokenCount)) }
                reply.removeSubrange(index...)
                draft.restart(with: reply)
                next = token
                closeChoices = []
                if runtime.endsReply(next) || reply.count >= maximumTokenCount { return reply }
            }
            if let trace = Self.trace { trace(guesses.map(\.token), accepted, next, []) }
            runtime.forget(from: start + Int32(reply.count))
            reply.append(next)
            draft.record(next)
            pending = [next]
            width = draft.isAwayFromSource ? Self.narrowPass - 1 : Self.widestPass - 1
            if reply.count >= maximumTokenCount, closeChoices.isEmpty { return reply }
        }
    }

    /// Reads the reply again with the usual numbers up to its last close choice, and stops at the first that differs.
    private func firstWrongChoice(
        in reply: [Int32], among closeChoices: [Int], start: Int32, exactCount: inout Int
    ) throws -> (index: Int, token: Int32)? {
        guard let last = closeChoices.last else { return nil }
        Self.stats.ties += closeChoices.count
        runtime.forget(from: start + Int32(exactCount))
        while exactCount < last {
            try checkCancellation()
            let end = min(exactCount + Self.exactPass, last)
            let choices = try runtime.readExactly(Array(reply[exactCount..<end]), startingAt: start + Int32(exactCount))
            Self.stats.exactTokens += end - exactCount
            for index in closeChoices where index > exactCount && index <= end {
                let token = choices[index - exactCount - 1].token
                if token != reply[index] {
                    Self.stats.wrongTies += 1
                    Self.wrongLeads.append(Self.leads[index] ?? -1)
                    exactCount = index
                    return (index, token)
                }
            }
            exactCount = end
        }
        return nil
    }
}
