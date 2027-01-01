import Foundation
import KeyVoxLinguistics

struct RepairWordToken: Equatable {
    let text: String
    let normalized: String
    let range: Range<String.Index>
}

struct RepairTaggedToken {
    let token: RepairWordToken
    let tag: LexicalRole?
    let lemma: String?

    /// Whether the word is not known in the role it was given, so it is likely another one.
    var hasUnknownRole: Bool {
        lemma == nil && [.noun, .verb, .adjective, .adverb].contains(tag)
    }
}

enum RepairTokenization {
    static func wordTokens(in text: String) -> [RepairWordToken] {
        var tokens: [RepairWordToken] = []
        var tokenStart: String.Index?
        var index = text.startIndex

        while index < text.endIndex {
            if isWordCharacter(text[index]) {
                if tokenStart == nil {
                    tokenStart = index
                }
            } else if let start = tokenStart {
                appendToken(in: text, range: start..<index, to: &tokens)
                tokenStart = nil
            }

            index = text.index(after: index)
        }

        if let start = tokenStart {
            appendToken(in: text, range: start..<text.endIndex, to: &tokens)
        }

        return tokens
    }

    static func taggedTokens(in text: String) -> [RepairTaggedToken] {
        let wordTokens = wordTokens(in: text)
        guard !wordTokens.isEmpty else { return [] }

        let words = RepairAnalysisCache.current?.words(in: text) { analyzedWords(wordTokens, in: text) }
            ?? analyzedWords(wordTokens, in: text)
        return zip(wordTokens, words).map { RepairTaggedToken(token: $0, tag: $1.role, lemma: $1.lemma) }
    }

    private static func analyzedWords(_ tokens: [RepairWordToken], in text: String) -> [RepairAnalysisCache.Word] {
        let analysis = TextLinguistics.analyze(
            text,
            features: [.roles, .lemmas, .wordBoundaries]
        )

        return tokens.map { token in
            let offset = NSRange(token.range, in: text).location
            let linguisticToken = analysis.token(atUTF16Offset: offset)
            return (linguisticToken?.role, linguisticToken?.lemma)
        }
    }

    private static func appendToken(
        in text: String,
        range: Range<String.Index>,
        to tokens: inout [RepairWordToken]
    ) {
        let tokenText = String(text[range])
        let normalized = tokenText
            .lowercased()
            .filter { character in
                character.isLetter || character.isNumber
            }
        guard !normalized.isEmpty else { return }
        tokens.append(RepairWordToken(text: tokenText, normalized: normalized, range: range))
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter
            || character.isNumber
            || isApostrophe(character)
    }

    /// Also single quotes, which are written the same way.
    static func isApostrophe(_ character: Character) -> Bool {
        character == "'" || character == "’" || character == "‘"
    }
}
