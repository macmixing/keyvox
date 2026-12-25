/// How a loaded model may check guesses for a reply that repeats its source text.
enum ReplyDrafting {
    case none
    /// A few tokens at a time, on an Apple GPU.
    case shortPasses
    /// Whole stretches of the reply, on the CPU with Accelerate.
    case longPasses
}
