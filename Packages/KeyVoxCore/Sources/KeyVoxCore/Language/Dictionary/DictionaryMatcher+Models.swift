import Foundation
import KeyVoxLinguistics

extension DictionaryMatcher {
    struct Token {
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
        /// Whether `tokens` are the parts around the apostrophes inside the entry's words.
        let splitsAtApostrophes: Bool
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

    struct ProposedReplacement {
        let tokenStart: Int
        let tokenEndExclusive: Int
        let range: NSRange
        let replacement: String
        let score: Double
        let requiresPeerSupport: Bool
        /// Whether the text already is the replacement, so it only keeps other entries from its words.
        let isAlreadyWritten: Bool

        init(
            tokenStart: Int,
            tokenEndExclusive: Int,
            range: NSRange,
            replacement: String,
            score: Double,
            requiresPeerSupport: Bool = false,
            isAlreadyWritten: Bool = false
        ) {
            self.tokenStart = tokenStart
            self.tokenEndExclusive = tokenEndExclusive
            self.range = range
            self.replacement = replacement
            self.score = score
            self.requiresPeerSupport = requiresPeerSupport
            self.isAlreadyWritten = isAlreadyWritten
        }
    }

    struct JoinedObservedForm {
        let normalized: String
        let singularizedSecondToken: Bool
        let replacementSuffix: String
    }
}
