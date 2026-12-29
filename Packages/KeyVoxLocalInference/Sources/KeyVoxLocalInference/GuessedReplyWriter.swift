/// Writes a reply by guessing its next tokens from the source text and letting the model check the guesses in one pass.
struct GuessedReplyWriter {
    /// Wider passes keep hardly more guesses per second, and every checked token takes memory for a full set of scores.
    static let maximumPassTokenCount = 16

    let startPosition: Int32
    let positionLimit: Int32
    let passTokenLimit: Int
    let maximumTokenCount: Int
    let endsReply: (Int32) -> Bool
    /// Reads tokens into the model's memory from a position on and returns what the model would write after each one.
    let read: ([Int32], Int32) throws -> [Int32]
    let forget: (_ position: Int32) -> Void

    func write(firstToken: Int32, source: [Int32]) throws -> [Int32] {
        let widestPass = min(Self.maximumPassTokenCount, passTokenLimit)
        var passTokenCount = widestPass
        var draft = GuessedReplyDraft(source: source)
        var reply: [Int32] = []
        var next = firstToken

        while reply.count < maximumTokenCount, !endsReply(next) {
            let position = startPosition + Int32(reply.count)
            reply.append(next)
            draft.record(next)

            let guesses = draft.tokens(limit: min(
                passTokenCount - 1,
                Int(positionLimit - position) - 1,
                maximumTokenCount - reply.count
            ))
            let choices = try read([next] + guesses, position)
            let kept = zip(guesses, choices).prefix { $0 == $1 }.map(\.0)
            kept.forEach { draft.record($0) }
            reply += kept
            next = choices[kept.count]

            if !guesses.isEmpty {
                forget(position + 1 + Int32(kept.count))
                // Down to a single guess while they keep failing, so a failed pass costs little more than one token.
                passTokenCount = min(2 * (kept.count + 1), widestPass)
            }
        }
        return reply
    }
}
