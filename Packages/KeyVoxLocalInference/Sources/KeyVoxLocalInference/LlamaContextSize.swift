/// Decides how many tokens the llama context holds. Its cache is allocated and zeroed in full, so it follows the request instead of the limit.
enum LlamaContextSize {
    /// Fits a dictation of a few hundred words together with its rewrite.
    static let initialTokenCount = 1_024

    /// Doubles from the initial size, so a run of slightly longer requests does not recreate the context each time.
    static func tokenCount(holding requiredTokenCount: Int, limit: Int) -> Int {
        var tokenCount = initialTokenCount
        while tokenCount < requiredTokenCount, tokenCount < limit {
            tokenCount *= 2
        }
        return min(tokenCount, limit)
    }
}
