/// The model calls that drafting needs.
protocol DraftedReplyRuntime {
    /// Reads `tokens` in one pass and returns the choices after the last `scoredCount` of them.
    func read(_ tokens: [Int32], startingAt position: Int32, scoredCount: Int) throws -> [DraftedReplyChoice]
    /// How many tokens `readExactly` accepts at `position`.
    func exactPassLimit(at position: Int32) -> Int
    /// Returns the choice after every token, with exactly the numbers that reading them one at a time gives.
    func readExactly(_ tokens: [Int32], startingAt position: Int32) throws -> [DraftedReplyChoice]
    func forget(from position: Int32)
    func endsReply(_ token: Int32) -> Bool
    func isWord(_ token: Int32) -> Bool
}

/// The best next token after a token that was read, and how far its score leads the runner-up.
struct DraftedReplyChoice: Equatable {
    var token: Int32
    var lead: Float
}
