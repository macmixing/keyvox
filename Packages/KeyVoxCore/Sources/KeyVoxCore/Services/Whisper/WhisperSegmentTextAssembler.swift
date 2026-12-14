import Foundation
import KeyVoxPronunciation
import KeyVoxLinguistics

struct WhisperSegmentTextAssembler: Sendable {
    private let continuationCapital: ContinuationCapital

    init(
        pronunciationLookup: PronunciationLookup,
        linguisticAnalyzer: any LinguisticAnalyzing = TextLinguistics.provider
    ) {
        continuationCapital = ContinuationCapital(
            pronunciationLookup: pronunciationLookup,
            linguisticAnalyzer: linguisticAnalyzer
        )
    }

    func assemble(
        _ segmentTexts: [String],
        after precedingText: String = "",
        languageCode: String? = nil,
        normalizesContinuationCasing: Bool
    ) async -> String {
        let punctuationNormalizer = TerminalPunctuationNormalizer()
        var assembled = ""

        for rawSegmentText in segmentTexts {
            let segmentText = normalizeWhitespace(rawSegmentText)
            guard !segmentText.isEmpty else { continue }

            let normalizedSegmentText: String
            let continuationContext = assembled.isEmpty ? precedingText : assembled
            if normalizesContinuationCasing,
               !continuationContext.isEmpty,
               !punctuationNormalizer.hasTerminalSentencePunctuation(continuationContext) {
                normalizedSegmentText = normalizeContinuationStart(
                    segmentText,
                    after: continuationContext,
                    languageCode: languageCode
                )
            } else {
                normalizedSegmentText = segmentText
            }

            if !assembled.isEmpty {
                assembled += " "
            }
            assembled += normalizedSegmentText
        }

        return assembled
    }

    private func normalizeContinuationStart(
        _ segmentText: String,
        after precedingText: String,
        languageCode: String?
    ) -> String {
        let combinedText = "\(precedingText) \(segmentText)"
        let segmentStart = combinedText.index(combinedText.endIndex, offsetBy: -segmentText.count)
        guard let wordRange = continuationCapital.lowercasableWord(
            in: combinedText,
            startingAt: NSRange(segmentStart..<combinedText.endIndex, in: combinedText),
            languageCode: languageCode
        ), let candidateRange = Range(wordRange, in: combinedText) else { return segmentText }

        let token = String(combinedText[candidateRange])

        let lowerOffset = combinedText.distance(from: segmentStart, to: candidateRange.lowerBound)
        let upperOffset = combinedText.distance(from: segmentStart, to: candidateRange.upperBound)
        let localLowerBound = segmentText.index(segmentText.startIndex, offsetBy: lowerOffset)
        let localUpperBound = segmentText.index(segmentText.startIndex, offsetBy: upperOffset)

        var normalized = segmentText
        normalized.replaceSubrange(localLowerBound..<localUpperBound, with: token.lowercased())
        return normalized
    }

    private func normalizeWhitespace(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
