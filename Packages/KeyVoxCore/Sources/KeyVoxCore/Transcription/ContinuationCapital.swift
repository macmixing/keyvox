import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

/// Finds a capital that only marks where an engine assumed a sentence began. The word must be an
/// ordinary dictionary word, never a name, with only its first letter capitalized.
struct ContinuationCapital: Sendable {
    let pronunciationLookup: PronunciationLookup
    let linguisticAnalyzer: any LinguisticAnalyzing

    /// The range of the first word in `range` when lowercasing it removes only that capital.
    func lowercasableWord(in text: String, startingAt range: NSRange, languageCode: String?) -> NSRange? {
        let analysis = linguisticAnalyzer.analyze(
            text,
            range: range,
            languageCode: languageCode,
            features: [.names],
            grouping: .words
        )
        guard let candidate = analysis.tokens.first,
              candidate.identity == .ordinaryWord,
              let candidateRange = Range(candidate.range, in: text) else { return nil }

        let token = String(text[candidateRange])
        guard token.count > 1,
              token.first?.isUppercase == true,
              token.dropFirst().allSatisfy({ !$0.isLetter || $0.isLowercase }),
              pronunciationLookup.pronunciation(for: DictionaryTextNormalization.normalizedToken(token)) != nil
        else { return nil }
        return candidate.range
    }
}
