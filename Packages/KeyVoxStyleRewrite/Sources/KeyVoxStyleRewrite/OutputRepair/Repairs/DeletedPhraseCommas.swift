import Foundation
import KeyVoxLinguistics

/// Decides whether a comma still belongs between two words after the model removed what was said between them.
/// The commas around a filler go with it, unless the sentence pauses there anyway.
final class DeletedPhraseCommas {
    private let original: String
    private let rewritten: String
    private lazy var originalTokens = RepairTokenization.taggedTokens(in: original)
    private lazy var rewrittenTokens = RepairTokenization.taggedTokens(in: rewritten)

    init(original: String, rewritten: String) {
        self.original = original
        self.rewritten = rewritten
    }

    /// Whether the comma the model kept after `index` should stay. `deleted` holds the removed words.
    func keepsComma(after index: Int, deleted: Range<Int>) -> Bool {
        let commaBefore = hasComma(after: deleted.lowerBound - 1)
        let commaAfter = hasComma(after: deleted.upperBound - 1)
        let isFiller = originalTokens[deleted].allSatisfy { [.interjection, .otherWord, nil].contains($0.tag) }
        let left = rewrittenTokens[index], right = rewrittenTokens[index + 1]
        if !commaBefore || !commaAfter {
            // One comma marks the speaker's own pause, except when it only introduces a filler.
            return commaAfter || !isFiller || endsSentence(after: deleted.upperBound - 1)
                || opensClause(index + 1) || left.token.normalized == right.token.normalized
        }

        // The word was only said twice, so the pause after its repeat is the pause after the word.
        if originalTokens[deleted.upperBound - 1].token.normalized == left.token.normalized { return true }
        if left.token.normalized == right.token.normalized { return !isFiller }
        if runsOn(left, into: right) { return false }
        guard isFiller else { return true }

        switch right.tag {
        case .pronoun, .conjunction, .interjection, .adverb, .determiner: return true
        case .verb: return hasVerb(before: index)
        case .adjective: return left.tag == .noun || left.tag == .adverb
        // Only a date gets here with a number, since any other number needs its noun.
        case .noun where left.tag == .number: return true
        default: return left.tag == .adverb
        }
    }

    /// Whether the comma after the opening word at `index` should come back with the words after it removed.
    func restoresOpeningComma(after index: Int, deleted: Range<Int>) -> Bool {
        let left = rewrittenTokens[index], right = rewrittenTokens[index + 1]
        if left.token.text.count > left.token.normalized.count || right.tag == .preposition { return false }
        // Two capitalized words in a row are a name.
        if left.tag == .noun, right.tag == .noun, right.token.text.first?.isUppercase == true { return false }
        switch left.tag {
        case .determiner, .preposition: return false
        case .noun, .pronoun:
            let isFiller = originalTokens[deleted].allSatisfy { [.interjection, .otherWord, nil].contains($0.tag) }
            return right.tag != .verb && (isFiller || right.tag != .noun)
        default: return true
        }
    }

    /// Whether the first word needs the second one to be complete, so a sentence never pauses between them.
    private func runsOn(_ left: RepairTaggedToken, into right: RepairTaggedToken) -> Bool {
        if left.lemma == "be" { return true }
        switch left.tag {
        case .preposition, .determiner, .conjunction, .pronoun: return true
        case .verb: return [.noun, .number, .determiner, .adjective].contains(right.tag)
        case .adjective: return right.tag == .noun
        // After a comma the number closes a date.
        case .number: return right.tag == .noun && !rewritten[..<left.token.range.lowerBound].hasSuffix(", ")
        default: return false
        }
    }

    private func opensClause(_ index: Int) -> Bool {
        switch rewrittenTokens[index].tag {
        case .conjunction: return true
        case .adverb: return index + 1 < rewrittenTokens.count && rewrittenTokens[index + 1].tag == .pronoun
        default: return false
        }
    }

    private func hasComma(after index: Int) -> Bool {
        let end = index + 1 < originalTokens.endIndex ? originalTokens[index + 1].token.range.lowerBound : original.endIndex
        return original[originalTokens[index].token.range.upperBound..<end].contains(",")
    }

    private func endsSentence(after index: Int) -> Bool {
        let end = index + 1 < originalTokens.endIndex ? originalTokens[index + 1].token.range.lowerBound : original.endIndex
        return original[originalTokens[index].token.range.upperBound..<end].contains { ".!?".contains($0) }
    }

    private func hasVerb(before index: Int) -> Bool {
        var end = rewrittenTokens[index].token.range.lowerBound
        for token in rewrittenTokens[..<index].reversed() {
            if rewritten[token.token.range.upperBound..<end].contains(where: { ".!?\n".contains($0) }) { return false }
            if token.tag == .verb { return true }
            end = token.token.range.lowerBound
        }
        return false
    }
}
