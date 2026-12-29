/// Writes a reply that mostly repeats a source text by guessing all of it and checking the guess in a few wide passes.
///
/// The reply has to be the one the model writes token by token. A wide pass rounds differently, and so does the memory
/// it leaves behind, so it only settles choices with a clear lead. Close ones are made again at the end, from memory
/// that holds the usual numbers.
struct DraftedReplyWriter {
    /// Bounds the memory for scores, 0.6 MB a token.
    static let widestPass = 64
    /// The widest pass for which the GPU library uses its cheaper kernels for few tokens.
    static let narrowPass = 8
    /// A lead changed by at most 0.33 between a wide pass and single tokens in everything that was measured.
    static let clearLead: Float = 0.5
    /// The GPU library reads fewer tokens with other kernels, so a shorter prompt end has to be read without guesses.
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
        // Length of the leading part of the reply whose memory holds the usual numbers.
        var exactCount = 0
        // What the model has not read yet: the prompt's end first, then the reply's last token.
        var pending = prompt
        while pending.count > batchLimit {
            try checkCancellation()
            _ = try runtime.read(
                Array(pending.prefix(batchLimit)), startingAt: start - Int32(pending.count), scoredCount: 0
            )
            pending.removeFirst(batchLimit)
        }
        var width = pending.count < Self.smallestSharedPromptEnd ? 0 : min(Self.widestPass, batchLimit - pending.count)

        while true {
            try checkCancellation()
            let position = start + Int32(reply.count) - Int32(reply.isEmpty ? pending.count : 1)
            let guesses = draft.guesses(limit: min(
                width,
                Int(positionLimit - position) - pending.count,
                maximumTokenCount - reply.count
            ))
            var choices = try runtime.read(
                pending + guesses.map(\.token), startingAt: position, scoredCount: guesses.count + 1
            )
            if reply.isEmpty, !guesses.isEmpty, choices[0].lead < Self.clearLead {
                // The prompt alone gives the usual numbers.
                runtime.forget(from: position)
                choices = try runtime.read(pending, startingAt: position, scoredCount: 1)
            }

            var accepted = 0
            while true {
                if choices[accepted].lead < Self.clearLead, !reply.isEmpty, reply.count < maximumTokenCount {
                    closeChoices.append(reply.count)
                }
                guard accepted < choices.count - 1,
                      choices[accepted].token == guesses[accepted].token,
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
            let position = start + Int32(exactCount)
            let end = min(exactCount + runtime.exactPassLimit(at: position), last)
            let choices = try runtime.readExactly(Array(reply[exactCount..<end]), startingAt: position)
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
