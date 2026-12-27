import Foundation
import KeyVoxLinguistics

/// Decides whether a comma still belongs between two words after the model removed what was said between them.
/// The comma the model wrote stays, unless it stands where no sentence pauses.
final class DeletedPhraseCommas {
    /// Pronouns that are never an object, so a verb after one always belongs to it.
    private static let subjectPronouns: Set<String> = ["i", "he", "she", "we", "they"]

    private let original: String
    private let rewritten: String
    private lazy var originalTokens = RepairTokenization.taggedTokens(in: original)
    private lazy var rewrittenTokens = RepairTokenization.taggedTokens(in: rewritten)

    init(original: String, rewritten: String) {
        self.original = original
        self.rewritten = rewritten
    }

    /// Whether the comma the model kept after `index` should stay. `deleted` holds the removed words.
    /// The model saw the whole sentence, so its comma only goes when no sentence pauses there.
    func keepsComma(after index: Int, deleted: Range<Int>) -> Bool {
        let left = rewrittenTokens[index], right = rewrittenTokens[index + 1]
        if runsOn(index) { return false }
        // A single comma that led into a filler goes with it when what follows still belongs to the verb.
        let introducesFiller = hasComma(after: deleted.lowerBound - 1) && !hasComma(after: deleted.upperBound - 1)
            && isFiller(deleted)
        return !(introducesFiller && left.tag == .verb && right.tag == .noun && !isCapitalized(right))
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
            return right.tag != .verb && (isFiller(deleted) || right.tag != .noun)
        default: return true
        }
    }

    /// Whether the word at `index` needs the next one to be complete, so a sentence never pauses between them.
    private func runsOn(_ index: Int) -> Bool {
        let left = rewrittenTokens[index], right = rewrittenTokens[index + 1]
        let previous = index > rewrittenTokens.startIndex ? rewrittenTokens[index - 1].tag : nil
        // With a comma of its own the next word is an aside, and a name can be someone spoken to.
        guard !hasWrittenComma(after: index + 1), right.tag != .noun || !isCapitalized(right) else { return false }

        switch left.tag {
        case .determiner: return right.tag == .noun || right.tag == .adjective || right.tag == .number
        case .adjective: return previous == .determiner && right.tag == .noun
        case .conjunction: return [.noun, .pronoun, .determiner, .verb, .adjective].contains(right.tag)
        // After a verb it can be the end of a phrasal verb.
        case .preposition:
            return previous != .verb && previous != .particle
                && [.noun, .determiner, .adjective, .number].contains(right.tag)
        // Any other pronoun can be an object, which can end a clause.
        case .pronoun: return Self.subjectPronouns.contains(left.token.normalized) && right.tag == .verb
        case .verb: return left.lemma == "be" && right.tag == .verb
        default: return false
        }
    }

    private func isFiller(_ words: Range<Int>) -> Bool {
        originalTokens[words].allSatisfy { [.interjection, .otherWord, nil].contains($0.tag) }
    }

    private func isCapitalized(_ word: RepairTaggedToken) -> Bool {
        word.token.text.first?.isUppercase == true
    }

    private func hasComma(after index: Int) -> Bool {
        let end = index + 1 < originalTokens.endIndex ? originalTokens[index + 1].token.range.lowerBound : original.endIndex
        return original[originalTokens[index].token.range.upperBound..<end].contains(",")
    }

    private func hasWrittenComma(after index: Int) -> Bool {
        rewritten[rewrittenTokens[index].token.range.upperBound...].first == ","
    }
}
