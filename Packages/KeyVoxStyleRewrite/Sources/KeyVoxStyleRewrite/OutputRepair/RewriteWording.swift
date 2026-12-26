/// How far a style may move away from the words that were dictated.
enum RewriteWording {
    /// The style tidies up but keeps the speaker's own words.
    case asSpoken
    /// The style may use another form of a word or other small grammar words.
    case mayReword
}
