import Foundation
import KeyVoxLinguistics

/// Decides whether a comma still belongs between two words after the model removed what was said between them.
/// The comma the model wrote stays, unless it stands where no sentence pauses.
final class DeletedPhraseCommas {
    /// Pronouns that are never an object, so a verb after one always belongs to it.
    private static let subjectPronouns: Set<String> = ["i", "he", "she", "we", "they"]
    /// Determiners that never stand alone, so the word after one always belongs to it.
    private static let attachedDeterminers: Set<String> = ["a", "an", "the", "my", "your", "our", "their"]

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
        // With a comma of its own the next word is an aside.
        guard !hasWrittenComma(after: index + 1) else { return false }
        if right.tag == .noun, isCapitalized(right) { return leadsToName(index) }

        switch left.tag {
        case .determiner:
            return Self.attachedDeterminers.contains(left.token.normalized)
                && [.noun, .adjective, .number].contains(right.tag)
        case .adjective: return previous == .determiner && right.tag == .noun && isOnlyClause(around: index)
        case .conjunction: return [.noun, .pronoun, .determiner, .verb, .adjective].contains(right.tag)
        // After a verb or its object it can be the end of a phrasal verb.
        case .preposition:
            return previous != .verb && previous != .particle && previous != .pronoun
                && [.noun, .determiner, .adjective, .number].contains(right.tag) && isOnlyClause(around: index)
        // Any other pronoun can be an object, which can end a clause.
        case .pronoun: return Self.subjectPronouns.contains(left.token.normalized) && right.tag == .verb
        case .verb: return left.lemma == "be" && right.tag == .verb && opensWithSubject(before: index)
        case .noun: return isBareSubject(endingAt: index) && right.tag == .verb && right.lemma != right.token.normalized
        default: return false
        }
    }

    /// Whether the name after `index` belongs to the word there. A name can also be someone spoken to, who is
    /// named at the end of a sentence, but never by a weekday or a month.
    private func leadsToName(_ index: Int) -> Bool {
        guard isOnlyClause(around: index) else { return false }
        let hasNext = index + 2 < sentence(at: index).upperBound
        // An inflected word after a name can be its verb, even when it is read as a noun.
        if hasNext, case let next = rewrittenTokens[index + 2], next.tag == .noun, next.lemma != next.token.normalized {
            return false
        }
        let name = rewrittenTokens[index + 1].token.normalized
        switch rewrittenTokens[index].tag {
        case .preposition: return CalendarNames.weekdays.contains(name) || CalendarNames.months.contains(name)
        case .verb: return hasNext
        default: return false
        }
    }

    /// Whether the sentence is one clause with its verb at or before `index`. Anything more, such as a second verb
    /// or a word that makes the first part depend on the rest, can be what the comma is for.
    private func isOnlyClause(around index: Int) -> Bool {
        let sentence = sentence(at: index)
        guard let verb = rewrittenTokens[sentence.lowerBound...index].firstIndex(where: { $0.tag == .verb }) else { return false }
        return opensWithSubject(before: verb)
            && !rewrittenTokens[(verb + 1)..<sentence.upperBound].contains { $0.tag == .verb || $0.tag == .conjunction }
            && !(index + 1..<sentence.upperBound).contains(where: hasWrittenComma)
    }

    /// Whether only a subject comes before the word at `index` in its sentence.
    private func opensWithSubject(before index: Int) -> Bool {
        let subject = rewrittenTokens[sentence(at: index).lowerBound..<index]
        if subject.count == 1, subject.first?.tag == .pronoun { return true }
        return !subject.isEmpty && subject.allSatisfy { [.determiner, .adjective, .number, .noun].contains($0.tag) }
    }

    /// Whether the sentence up to `index` is only a determiner and its noun. With an adjective it can also say when
    /// something happened.
    private func isBareSubject(endingAt index: Int) -> Bool {
        let subject = rewrittenTokens[sentence(at: index).lowerBound...index]
        guard let first = subject.first, Self.attachedDeterminers.contains(first.token.normalized) else { return false }
        return subject.count > 1 && subject.dropFirst().allSatisfy { $0.tag == .noun }
            && !(index + 1..<sentence(at: index).upperBound).contains(where: hasWrittenComma)
    }

    private func sentence(at index: Int) -> Range<Int> {
        var lower = index, upper = index + 1
        while lower > 0, !endsSentence(after: lower - 1) { lower -= 1 }
        while upper < rewrittenTokens.count, !endsSentence(after: upper - 1) { upper += 1 }
        return lower..<upper
    }

    private func endsSentence(after index: Int) -> Bool {
        SentencePunctuation.endsSentence(
            in: rewritten[rewrittenTokens[index].token.range.upperBound..<rewrittenTokens[index + 1].token.range.lowerBound]
        )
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
