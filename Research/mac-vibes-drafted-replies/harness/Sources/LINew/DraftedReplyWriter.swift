/// The best next token after a token that was read, and how far its score leads.
typealias DraftedReplyChoice = (token: Int32, lead: Float)

protocol DraftedReplyRuntime {
    /// Reads `tokens` in one pass and returns the choices after the last `scoredCount` of them.
    func read(_ tokens: [Int32], startingAt position: Int32, scoredCount: Int) throws -> [DraftedReplyChoice]
    /// The same for every token, with exactly the numbers that reading them one at a time gives.
    func readExactly(_ tokens: [Int32], startingAt position: Int32) throws -> [DraftedReplyChoice]
    func forget(from position: Int32)
    func endsReply(_ token: Int32) -> Bool
    func isWord(_ token: Int32) -> Bool
}

/// Writes a reply that mostly repeats a source text by guessing all of it and checking the guess in a few wide passes.
/// A wide pass rounds differently from one token at a time, so it only settles choices with a clear lead. Close ones
/// are made again at the end, from memory that holds the usual numbers.
struct DraftedReplyWriter {
    /// Bounds the memory for scores, 0.6 MB a token.
    static let widestPass = 64
    /// The widest pass for which the GPU library uses its cheaper kernels for few tokens.
    static let narrowPass = 8
    static let exactPass = 32
    /// About three times the largest change of a lead that was measured between a wide pass and single tokens.
    static let clearLead: Float = 0.3
    /// Shorter passes use other kernels, so a shorter prompt end has to be read alone, as usual.
    static let smallestSharedPromptEnd = 20

    let runtime: any DraftedReplyRuntime
    let batchLimit: Int
    let positionLimit: Int32
    let maximumTokenCount: Int
    let checkCancellation: () throws -> Void

    func write(prompt: [Int32], source: [Int32]) throws -> [Int32] {
        let start = Int32(prompt.count)
        var draft = SourceTextDraft(source: source, isWord: runtime.isWord)
        var reply: [Int32] = []
        var closeChoices: [Int] = []
        var exactCount = 0
        // What the model has not read yet: the prompt's end first, then the reply's last token.
        var pending = prompt
        while pending.count > batchLimit {
            try checkCancellation()
            let part = Array(pending.prefix(batchLimit))
            _ = try runtime.read(part, startingAt: start - Int32(pending.count), scoredCount: 0)
            pending.removeFirst(batchLimit)
        }
        var width = pending.count < Self.smallestSharedPromptEnd ? 0 : min(Self.widestPass, batchLimit - pending.count)

        while true {
            try checkCancellation()
            let position = start + Int32(reply.count - (reply.isEmpty ? pending.count : 1))
            let room = min(width, Int(positionLimit - position) - pending.count, maximumTokenCount - reply.count)
            let guesses = draft.guesses(limit: room)
            var choices = try runtime.read(
                pending + guesses.map(\.token), startingAt: position, scoredCount: guesses.count + 1
            )
            if reply.isEmpty, !guesses.isEmpty, choices[0].lead < Self.clearLead {
                runtime.forget(from: position)
                choices = try runtime.read(pending, startingAt: position, scoredCount: 1)
            }

            var accepted = 0
            while true {
                let index = reply.count
                if choices[accepted].lead < Self.clearLead, index > 0 { closeChoices.append(index) }
                guard accepted < choices.count - 1, choices[accepted].token == guesses[accepted].token,
                      !runtime.endsReply(guesses[accepted].token) else { break }
                reply.append(guesses[accepted].token)
                draft.record(guesses[accepted].token)
                accepted += 1
            }
            for (choice, guess) in zip(choices, guesses).dropFirst(accepted) where !runtime.endsReply(choice.token) {
                draft.learn(choice.token, inPlaceOf: guess)
            }

            var next = choices[accepted].token
            if runtime.endsReply(next) || reply.count >= maximumTokenCount {
                let wrong = try firstWrongChoice(
                    in: reply + [next], among: closeChoices, start: start, exactCount: &exactCount
                )
                guard let wrong else { return reply }
                reply.removeSubrange(wrong.index...)
                draft.restart(with: reply)
                closeChoices = []
                next = wrong.token
                if runtime.endsReply(next) { return reply }
            }
            runtime.forget(from: start + Int32(reply.count))
            reply.append(next)
            draft.record(next)
            pending = [next]
            width = (draft.isAwayFromSource ? Self.narrowPass : Self.widestPass) - 1
        }
    }

    /// Reads the reply again with the usual numbers up to its last close choice and stops at the first that differs.
    private func firstWrongChoice(
        in reply: [Int32], among closeChoices: [Int], start: Int32, exactCount: inout Int
    ) throws -> (index: Int, token: Int32)? {
        guard let last = closeChoices.last else { return nil }
        runtime.forget(from: start + Int32(exactCount))
        while exactCount < last {
            try checkCancellation()
            let end = min(exactCount + Self.exactPass, last)
            let choices = try runtime.readExactly(
                Array(reply[exactCount..<end]), startingAt: start + Int32(exactCount)
            )
            for index in closeChoices where index > exactCount && index <= end {
                let token = choices[index - exactCount - 1].token
                if token != reply[index] {
                    exactCount = index
                    return (index, token)
                }
            }
            exactCount = end
        }
        return nil
    }
}
