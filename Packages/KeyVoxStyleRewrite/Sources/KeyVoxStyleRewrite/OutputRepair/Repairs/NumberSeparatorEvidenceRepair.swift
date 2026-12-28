import Foundation
import KeyVoxLinguistics

struct NumberSeparatorEvidenceRepair {
    private enum CandidateKind {
        case time
        case decimal
        case ambiguous
    }

    /// A text with everything a candidate is judged by, found once for all candidates in it.
    private final class CandidateText {
        let text: String
        private let tagged: (String) -> [RepairTaggedToken]
        private(set) lazy var taggedWords = tagged(text)
        private(set) lazy var linguisticTokens = taggedWords.map {
            LinguisticToken(range: NSRange($0.token.range, in: text), role: $0.tag, lemma: $0.lemma)
        }

        init(_ text: String, tagged: @escaping (String) -> [RepairTaggedToken]) {
            self.text = text
            self.tagged = tagged
        }
    }

    /// An amount after a currency symbol is a price, never a time.
    private static let dotSeparatedCandidatePattern = "(?<!\(CurrencyUnits.symbolPattern))" + #"(?<![\w.])([1-9]|1[0-2])\.([0-5][0-9])(?![\w]|\.[\w])"#
    private static let strongSentenceTerminalExpression = try? NSRegularExpression(
        pattern: #"^\p{Sentence_Break=STerm}"#
    )

    private static let maximumInterveningWordTokenCount = 4

    private let taggedTokens: (String) -> [RepairTaggedToken]

    init(taggedTokens: @escaping (String) -> [RepairTaggedToken] = RepairTokenization.taggedTokens(in:)) {
        self.taggedTokens = taggedTokens
    }

    func repair(original: String, rewritten: String) -> String {
        let separatorEvidence = numericSeparatorEvidence(in: original)
        let colonSeparatedRepaired = RepairMatching.replacingMatches(
            in: rewritten,
            pattern: #"(?<![\w:])([1-9]|1[0-2]):([0-5][0-9])(?![\w:])"#,
            options: []
        ) { match, nsText in
            guard match.numberOfRanges == 3 else {
                return nil
            }

            let hour = nsText.substring(with: match.range(at: 1))
            let minute = nsText.substring(with: match.range(at: 2))
            let decimal = "\(hour).\(minute)"
            return separatorEvidence.decimalSeparatedRuns.contains(decimal) ? decimal : nil
        }

        let dotSeparatedRepaired = RepairMatching.replacingMatches(
            in: colonSeparatedRepaired,
            pattern: Self.dotSeparatedCandidatePattern,
            options: []
        ) { match, nsText in
            guard match.numberOfRanges == 3,
                  separatorEvidence.timeSeparatedRuns.contains(nsText.substring(with: match.range)),
                  !separatorEvidence.decimalSeparatedRuns.contains(nsText.substring(with: match.range)) else {
                return nil
            }

            let hour = nsText.substring(with: match.range(at: 1))
            let minute = nsText.substring(with: match.range(at: 2))
            return "\(hour):\(minute)"
        }

        let text = dotSeparatedRepaired
        let tokens = RepairTokenization.wordTokens(in: text)
        let edits = SpokenDecimal.all(in: tokens, text: text).map { decimal -> NumberEvidenceRepairSupport.Edit in
            let words = tokens[decimal.tokens]
            return (words[words.startIndex].range.lowerBound..<words[words.endIndex - 1].range.upperBound, decimal.text)
        }
        return NumberEvidenceRepairSupport.applying(edits, to: text)
    }

    private func numericSeparatorEvidence(in text: String) -> (
        decimalSeparatedRuns: Set<String>,
        timeSeparatedRuns: Set<String>
    ) {
        var decimalSeparatedRuns = Set(SpokenDecimal.all(in: RepairTokenization.wordTokens(in: text), text: text).map(\.text))
        var timeSeparatedRuns: Set<String> = []
        let candidateText = CandidateText(text, tagged: taggedTokens)

        RepairMatching.inspectingMatches(
            in: text,
            pattern: Self.dotSeparatedCandidatePattern,
            options: []
        ) { match, nsText in
            guard match.numberOfRanges == 3 else { return }
            let separatorRun = nsText.substring(with: match.range)
            switch candidateKind(match: match, in: candidateText) {
            case .time:
                timeSeparatedRuns.insert(separatorRun)
            case .decimal:
                decimalSeparatedRuns.insert(separatorRun)
            case .ambiguous:
                break
            }
        }

        RepairMatching.inspectingMatches(
            in: text,
            pattern: #"(?<![\w:])([1-9]|1[0-2]):([0-5][0-9])(?![\w:])"#,
            options: []
        ) { match, nsText in
            guard match.numberOfRanges == 3 else { return }
            let hour = nsText.substring(with: match.range(at: 1))
            let minute = nsText.substring(with: match.range(at: 2))
            timeSeparatedRuns.insert("\(hour).\(minute)")
        }

        return (decimalSeparatedRuns, timeSeparatedRuns)
    }

    private func candidateKind(match: NSTextCheckingResult, in text: CandidateText) -> CandidateKind {
        guard let candidateRange = Range(match.range, in: text.text) else { return .ambiguous }

        let next = followingWord(after: candidateRange.upperBound, in: text)
        if text.text[candidateRange.upperBound...].hasPrefix("%") || next.map(isMeasureOrMoney) == true {
            return .decimal
        }
        if next.map({ MeasureUnits.followsHour($0.token.normalized) }) == true {
            return .time
        }
        let meaning = NumberMeaning(ofNumberAt: match.range, in: text.text, tokens: text.linguisticTokens)
        if meaning == .value {
            return .decimal
        }
        if isStrongSentenceTerminatingCandidate(candidateRange: candidateRange, in: text) {
            return .time
        }

        let preceding = text.taggedWords.prefix { $0.token.range.upperBound <= candidateRange.lowerBound }
        if meaning == nil, isClockTime(after: preceding) {
            return .time
        }
        // The object of a verb with a day behind it is what happened that day, not when.
        if preceding.last?.tag == .verb, preceding.last?.lemma != "be", next.map({ RelativeDayNames.days.contains($0.token.normalized) }) == true {
            return .decimal
        }
        // Without a sign of either, the model read the whole sentence and knows best.
        return .ambiguous
    }

    /// Whether the words say the hour something happens at. What only is at a number, such as a rate, can be anything.
    private func isClockTime(after words: ArraySlice<RepairTaggedToken>) -> Bool {
        guard let preposition = words.suffix(Self.maximumInterveningWordTokenCount + 1).lastIndex(where: {
            $0.token.normalized == RelativeDayNames.clockPreposition
        }) else {
            return false
        }
        // Only fillers and words like about can stand between them.
        let isJoined = !words[words.index(after: preposition)...].contains {
            [.noun, .verb, .pronoun, .determiner].contains($0.tag) || RepairNumberParsing.numericValue(for: $0.token) != nil
        }
        return isJoined && words[..<preposition].last?.lemma != "be"
    }

    private func isMeasureOrMoney(_ word: RepairTaggedToken) -> Bool {
        MeasureUnits.measures(word.token.normalized) || MoneyWords.contains(word)
    }

    private func followingWord(after index: String.Index, in text: CandidateText) -> RepairTaggedToken? {
        guard let word = text.taggedWords.first(where: { $0.token.range.lowerBound >= index }),
              text.text[index..<word.token.range.lowerBound].allSatisfy(\.isWhitespace) else {
            return nil
        }
        return word
    }

    private func isStrongSentenceTerminatingCandidate(
        candidateRange: Range<String.Index>,
        in candidateText: CandidateText
    ) -> Bool {
        let ends = [candidateRange.upperBound, followingWord(after: candidateRange.upperBound, in: candidateText)?.token.range.upperBound]
        return ends.compactMap { $0 }.contains { end in
            let context = String(candidateText.text[end...].drop(while: \.isWhitespace).prefix(1))
            return Self.strongSentenceTerminalExpression?.firstMatch(
                in: context,
                range: NSRange(context.startIndex..., in: context)
            ) != nil
        }
    }
}
