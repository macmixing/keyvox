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
        /// Nil when the phrase is written with letters, digits, spaces, and apostrophes inside words only.
        let symbols: DictionaryEntrySymbols?
        let apostropheForm: ApostropheForm
        /// Whether the text would hold other tokens if the entry were written there.
        let isAlternativeForm: Bool

        enum ApostropheForm {
            case whole
            /// `tokens` are the parts around the apostrophes inside the entry's words.
            case split
        }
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
        let difference: Difference

        /// What the replacement changes in the text.
        enum Difference {
            /// The text already is the replacement, which only keeps other entries from its words.
            case none
            case capitals
            case words
        }

        init(
            tokenStart: Int,
            tokenEndExclusive: Int,
            range: NSRange,
            replacement: String,
            score: Double,
            requiresPeerSupport: Bool = false,
            difference: Difference = .words
        ) {
            self.tokenStart = tokenStart
            self.tokenEndExclusive = tokenEndExclusive
            self.range = range
            self.replacement = replacement
            self.score = score
            self.requiresPeerSupport = requiresPeerSupport
            self.difference = difference
        }
    }

    struct Selection: Sendable {
        /// The text with its email addresses written out, which the ranges are in.
        let text: String
        var tokens: [Token] = []
        /// How the tokens sound, where entries may be found by their sound.
        var sounds: SoundMatchText?
        var replacements: [ProposedReplacement] = []
        var stats = DebugStats.empty
    }

    struct JoinedObservedForm {
        let normalized: String
        let singularizedSecondToken: Bool
        let replacementSuffix: String
    }
}
