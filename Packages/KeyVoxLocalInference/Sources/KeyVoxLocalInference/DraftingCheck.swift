/// Compares wide passes with single tokens on the Mac it runs on.
///
/// The writer's limits come from measured chips. Another GPU may round differently, and drafting could then change the
/// text, so it stays off unless this check passes. The tokens mean nothing: only the numbers are compared.
struct DraftingCheck {
    private static let promptCount = 40
    private static let replyCount = 32
    static let tokenCount = promptCount + replyCount
    /// Spreads the tokens over the vocabulary.
    private static let tokenStep = 997
    /// More than twice what these tokens show on the measured chips. Rarer, larger changes have to stay below the writer's
    /// clear lead.
    static let largestLeadChange: Float = 0.2

    let runtime: any DraftedReplyRuntime
    let vocabularyCount: Int

    func passes() throws -> Bool {
        let tokens = (1...Self.tokenCount).map { Int32($0 * Self.tokenStep % vocabularyCount) }
        let prompt = Array(tokens.prefix(Self.promptCount))
        let reply = Array(tokens.suffix(Self.replyCount))
        let start = Int32(prompt.count)
        defer { runtime.forget(from: 0) }

        runtime.forget(from: 0)
        _ = try runtime.read(prompt, startingAt: 0, scoredCount: 1)
        let single = try read(reply, startingAt: start, passLimit: 1)

        runtime.forget(from: start)
        let narrow = try read(reply, startingAt: start, passLimit: DraftedReplyWriter.narrowPass)

        runtime.forget(from: 0)
        let wide = try runtime.read(tokens, startingAt: 0, scoredCount: reply.count)

        // Follows the prompt memory that the wide pass left, as in a drafted reply.
        runtime.forget(from: start)
        let exact = try runtime.readExactly(reply, startingAt: start)

        return exact == single && [narrow, wide].allSatisfy { choices in
            zip(choices, single).allSatisfy { Self.leadChange($0, $1) <= Self.largestLeadChange }
        }
    }

    private func read(_ tokens: [Int32], startingAt start: Int32, passLimit: Int) throws -> [DraftedReplyChoice] {
        try stride(from: 0, to: tokens.count, by: passLimit).flatMap { index in
            let pass = Array(tokens[index..<min(index + passLimit, tokens.count)])
            return try runtime.read(pass, startingAt: start + Int32(index), scoredCount: pass.count)
        }
    }

    private static func leadChange(_ choice: DraftedReplyChoice, _ usual: DraftedReplyChoice) -> Float {
        choice.token == usual.token ? abs(choice.lead - usual.lead) : choice.lead + usual.lead
    }
}
