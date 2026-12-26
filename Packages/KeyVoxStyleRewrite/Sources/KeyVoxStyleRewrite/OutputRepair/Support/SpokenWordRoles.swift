import Foundation
import KeyVoxLinguistics

extension RepairWordToken {
    var hasDigit: Bool { normalized.contains(where: \.isNumber) }

    /// The one pronoun that is a capital letter wherever it stands.
    var isFirstPerson: Bool { text.first == "I" && text.dropFirst().first?.isLetter != true }
}

extension RepairTaggedToken {
    /// Words that carry what was said, apart from the small words that tie a sentence together.
    var isContentWord: Bool {
        switch tag {
        case .noun, .verb, .adjective, .number, .ordinal: return true
        default: return false
        }
    }

    /// Content words, and words the analyzer has no role for, as with rare names.
    var namesSomething: Bool { isContentWord || tag == nil || tag == .otherWord }

    var isFunctionWord: Bool {
        switch tag {
        case .pronoun, .determiner, .preposition, .conjunction, .particle: return true
        default: return false
        }
    }

    /// A sound made while thinking. These are interjections spelled with nothing but a held vowel or a hum, which
    /// tells them apart from interjections that mean something.
    var isHesitation: Bool {
        tag == .interjection && token.normalized.allSatisfy { "aeuhmr".contains($0) }
    }

    /// Whether the word is only capitalized because it opens a sentence. Nouns may be names, so they keep theirs.
    var losesCapitalInsideSentence: Bool {
        guard let tag, tag != .noun else { return false }
        return !token.isFirstPerson && !token.text.dropFirst().contains(where: \.isUppercase)
    }

    /// The base form, so that different forms of a word count as the same one.
    var root: String { lemma?.lowercased() ?? token.normalized }
}
