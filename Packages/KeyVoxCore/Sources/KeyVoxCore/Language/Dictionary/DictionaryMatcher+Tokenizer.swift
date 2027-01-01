import Foundation
import KeyVoxPronunciation
import KeyVoxLinguistics

extension DictionaryMatcher {
    private static let wordExpression = try? NSRegularExpression(pattern: "\\b[\\p{L}\\p{N}']+\\b")

    func tokenize(_ text: String) -> [Token] {
        let analysis = TextLinguistics.analyze(text)
        return words(of: text).map { word in
            Token(
                raw: word.raw,
                normalized: word.normalized,
                range: word.range,
                phonetic: encoder.scoringSignature(for: word.normalized, lexicon: lexicon),
                lexicalClass: analysis.token(atUTF16Offset: word.range.location)?.role
            )
        }
    }

    /// The tokens without what it takes longest to work out: their signatures and their roles.
    func words(of text: String) -> [Token] {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        guard let regex = Self.wordExpression else { return [] }

        return regex
            .matches(in: text, options: [], range: fullRange)
            .compactMap { match in
                let raw = nsText.substring(with: match.range)
                let normalized = DictionaryTextNormalization.normalizedToken(raw)
                guard !normalized.isEmpty else { return nil }
                guard Range(match.range, in: text) != nil else { return nil }

                return Token(raw: raw, normalized: normalized, range: match.range, phonetic: "")
            }
    }

    func combinedRange(from tokens: [Token]) -> NSRange {
        guard let first = tokens.first, let last = tokens.last else {
            return NSRange(location: 0, length: 0)
        }

        let start = first.range.location
        let end = last.range.location + last.range.length
        return NSRange(location: start, length: end - start)
    }
}
