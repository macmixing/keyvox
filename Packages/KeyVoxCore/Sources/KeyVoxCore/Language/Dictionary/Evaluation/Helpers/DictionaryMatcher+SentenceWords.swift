import KeyVoxLinguistics
import KeyVoxPronunciation

/// Words that hold a sentence together rather than name something.
extension DictionaryMatcher {
    func isGrammaticalWord(_ token: Token) -> Bool {
        // Roles of rare short words are often guesses, and some analyzers call a number word a determiner.
        guard token.normalized.count == 1 || lexicon.isCommonWord(token.normalized),
              !DictionaryNumericTokens.isNumberToken(token.normalized) else { return false }
        return switch token.lexicalClass {
        case .pronoun, .determiner, .particle, .preposition, .conjunction: true
        default: false
        }
    }

    /// Whether the last of several words introduces the noun behind them, so that it was not said as a part of a name.
    func endsWithDeterminerOfNextWord(_ window: Range<Int>, tokens: [Token], text: String) -> Bool {
        guard window.count > 1, window.upperBound < tokens.count,
              let last = tokens[window].last, last.lexicalClass == .determiner, isGrammaticalWord(last),
              textBetweenTokens(before: window.upperBound, tokens: tokens, text: text).allSatisfy(\.isWhitespace)
        else { return false }
        return switch tokens[window.upperBound].lexicalClass {
        case .noun, .adjective, .adverb: true
        default: false
        }
    }
}
