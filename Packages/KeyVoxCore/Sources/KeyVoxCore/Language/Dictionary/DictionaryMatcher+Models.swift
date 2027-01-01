import Foundation
import KeyVoxLinguistics

extension DictionaryMatcher {
    struct Token: Sendable {
        let raw: String
        let normalized: String
        let range: NSRange
        let phonetic: String
        let lexicalClass: LexicalRole?

        init(
            raw: String,
            normalized: String,
            range: NSRange,
            phonetic: String,
            lexicalClass: LexicalRole? = nil
        ) {
            self.raw = raw
            self.normalized = normalized
            self.range = range
            self.phonetic = phonetic
            self.lexicalClass = lexicalClass
        }
    }

    struct CompiledEntry {
        let phrase: String
        let normalizedPhrase: String
        let matchingNormalizedPhrases: [String]
        let tokens: [String]
        let numericSourceTokens: [String?]
        let phoneticPhrase: String
        /// Set only when the entry is a stylized single token.
        let stylizedFallbackPhonetic: String?
    }

    typealias ObservedForm = (
        normalized: String,
        phonetic: String,
        replacementSuffix: String,
        numericSourceTokens: [String?]
    )

    struct Candidate {
        let entry: CompiledEntry
        let score: ReplacementScore
        let replacementSuffix: String
    }

    struct ProposedReplacement: Sendable {
        let tokenStart: Int
        let tokenEndExclusive: Int
        let range: NSRange
        let replacement: String
        let score: Double
        let requiresPeerSupport: Bool

        init(
            tokenStart: Int,
            tokenEndExclusive: Int,
            range: NSRange,
            replacement: String,
            score: Double,
            requiresPeerSupport: Bool = false
        ) {
            self.tokenStart = tokenStart
            self.tokenEndExclusive = tokenEndExclusive
            self.range = range
            self.replacement = replacement
            self.score = score
            self.requiresPeerSupport = requiresPeerSupport
        }
    }

    struct Selection: Sendable {
        /// The text with its email addresses written out, which the ranges are in.
        let text: String
        var tokens: [Token] = []
        var replacements: [ProposedReplacement] = []
        var stats = DebugStats.empty
    }

    struct JoinedObservedForm {
        let normalized: String
        let singularizedSecondToken: Bool
        let replacementSuffix: String
    }
}
