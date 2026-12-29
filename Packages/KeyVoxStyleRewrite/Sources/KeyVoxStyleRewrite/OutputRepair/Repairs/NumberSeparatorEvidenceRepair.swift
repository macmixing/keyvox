import Foundation
import NaturalLanguage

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
        private(set) lazy var words = RepairTokenization.wordTokens(in: text)
        private(set) lazy var taggedWords = tagged(text)
        private(set) lazy var detectedDates = NumberSeparatorEvidenceRepair.dateDetector
            .map { NumberSeparatorEvidenceRepair.detectedRanges(in: text, using: $0) } ?? []
        private lazy var sentenceTokenizer: NLTokenizer = {
            let tokenizer = NLTokenizer(unit: .sentence)
            tokenizer.string = text
            return tokenizer
        }()

        init(_ text: String, tagged: @escaping (String) -> [RepairTaggedToken]) {
            self.text = text
            self.tagged = tagged
        }

        func sentence(at index: String.Index) -> Range<String.Index> {
            sentenceTokenizer.tokenRange(at: index)
        }
    }

    /// An amount after a currency symbol is a price, never a time.
    private static let dotSeparatedCandidatePattern = "(?<!\(CurrencyUnits.symbolPattern))" + #"(?<![\w.])([1-9]|1[0-2])\.([0-5][0-9])(?![\w]|\.[\w])"#
    private static let strongSentenceTerminalExpression = try? NSRegularExpression(
        pattern: #"^\p{Sentence_Break=STerm}"#
    )

    private static let maximumInterveningWordTokenCount = 4
    /// Words around a candidate that the date detector gets to see when others are left out next to it.
    private static let detectionReach = 12
    private static let maximumTrailingWordTokenCount = 1

    private static let dateDetector: NSDataDetector? = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.date.rawValue
    )

    private let taggedTokens: (String) -> [RepairTaggedToken]

    init(taggedTokens: @escaping (String) -> [RepairTaggedToken] = RepairTokenization.taggedTokens(in:)) {
        self.taggedTokens = taggedTokens
    }

    func repair(original: String, rewritten: String) -> String {
        let separatorEvidence = numericSeparatorEvidence(in: original)
        let candidateText = CandidateText(rewritten, tagged: taggedTokens)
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
            guard separatorEvidence.decimalSeparatedRuns.contains(decimal),
                  let candidateRange = Range(match.range, in: rewritten),
                  !isStrongSentenceTerminatingCandidate(candidateRange: candidateRange, in: candidateText) else {
                return nil
            }

            return decimal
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
        guard let candidateRange = Range(match.range, in: text.text) else {
            return .decimal
        }

        if isDetectedTime(candidateRange: candidateRange, among: text.detectedDates, in: text.text) {
            return .time
        }

        if isStrongSentenceTerminatingCandidate(candidateRange: candidateRange, in: text) {
            return .time
        }

        let prepositionBound = isPrepositionBoundTerminatingCandidate(
            candidateRange: candidateRange,
            in: text
        )
        if prepositionBound == true {
            return .time
        }

        if let dateDetector = Self.dateDetector,
           isDetectedTimeAfterElidingInterveningWords(
               candidateRange: candidateRange,
               in: text,
               using: dateDetector
           ) {
            return .time
        }

        return prepositionBound == nil ? .ambiguous : .decimal
    }

    private func isStrongSentenceTerminatingCandidate(
        candidateRange: Range<String.Index>,
        in candidateText: CandidateText
    ) -> Bool {
        let text = candidateText.text
        let sentenceRange = candidateText.sentence(at: candidateRange.lowerBound)

        let trailingTokens = candidateText.words.filter {
            $0.range.lowerBound >= candidateRange.upperBound
                && $0.range.lowerBound < sentenceRange.upperBound
        }
        guard trailingTokens.count <= Self.maximumTrailingWordTokenCount else {
            return false
        }

        let terminalContextStart: String.Index
        if let trailingToken = trailingTokens.first {
            guard text[candidateRange.upperBound..<trailingToken.range.lowerBound].allSatisfy(\.isWhitespace) else {
                return false
            }
            terminalContextStart = trailingToken.range.upperBound
        } else {
            terminalContextStart = candidateRange.upperBound
        }

        let terminalContext = String(text[terminalContextStart..<sentenceRange.upperBound])
            .drop(while: \.isWhitespace)
        guard !terminalContext.isEmpty,
              let expression = Self.strongSentenceTerminalExpression else {
            return false
        }

        let probe = String(terminalContext)
        let probeRange = NSRange(probe.startIndex..<probe.endIndex, in: probe)
        return expression.firstMatch(in: probe, options: [], range: probeRange) != nil
    }

    private func isPrepositionBoundTerminatingCandidate(
        candidateRange: Range<String.Index>,
        in candidateText: CandidateText
    ) -> Bool? {
        let text = candidateText.text
        let sentenceRange = candidateText.sentence(at: candidateRange.lowerBound)
        let tokens = candidateText.taggedWords
        guard tokens.contains(where: {
            ($0.tag != nil && $0.tag != .otherWord) || $0.lemma != nil
        }) else {
            return nil
        }
        guard let precedingToken = tokens.last(where: {
            $0.token.range.upperBound <= candidateRange.lowerBound
        }), precedingToken.tag == .preposition else {
            return false
        }

        if let followingToken = tokens.first(where: {
            $0.token.range.lowerBound >= candidateRange.upperBound
                && $0.token.range.lowerBound < sentenceRange.upperBound
        }) {
            return followingToken.tag == .interjection
        }

        return text[candidateRange.upperBound..<sentenceRange.upperBound].allSatisfy {
            $0.isWhitespace || $0.isPunctuation
        }
    }

    private func isDetectedTimeAfterElidingInterveningWords(
        candidateRange: Range<String.Index>,
        in candidateText: CandidateText,
        using dateDetector: NSDataDetector
    ) -> Bool {
        let text = candidateText.text
        let tokens = candidateText.words
        let precedingTokens = tokens.filter { $0.range.upperBound <= candidateRange.lowerBound }
        guard !precedingTokens.isEmpty else { return false }

        let firstVisibleIndex = max(0, precedingTokens.count - Self.maximumInterveningWordTokenCount - Self.detectionReach)
        let followingToken = tokens.filter { $0.range.lowerBound >= candidateRange.upperBound }.prefix(Self.detectionReach).last
        let visibleText = text[precedingTokens[firstVisibleIndex].range.lowerBound
            ..< (followingToken?.range.upperBound ?? text.endIndex)]

        var suffixStartIndex = precedingTokens.count
        var currentBoundary = candidateRange.lowerBound
        var elidedTokenCount = 0
        while suffixStartIndex > 0,
              elidedTokenCount < Self.maximumInterveningWordTokenCount {
            let token = precedingTokens[suffixStartIndex - 1]
            guard RepairNumberParsing.numericValue(for: token) == nil,
                  text[token.range.upperBound..<currentBoundary].allSatisfy(\.isWhitespace) else {
                break
            }

            suffixStartIndex -= 1
            elidedTokenCount += 1
            currentBoundary = token.range.lowerBound

            let removalRange = token.range.lowerBound..<candidateRange.lowerBound
            if isDetectedTimeAfterEliding(
                removalRange: removalRange,
                candidateRange: candidateRange,
                in: visibleText,
                using: dateDetector
            ) {
                return true
            }
        }

        return false
    }

    private func isDetectedTimeAfterEliding(
        removalRange: Range<String.Index>,
        candidateRange: Range<String.Index>,
        in text: Substring,
        using dateDetector: NSDataDetector
    ) -> Bool {
        let prefix = String(text[..<removalRange.lowerBound])
        let candidateText = String(text[candidateRange])
        let suffix = String(text[candidateRange.upperBound...])
        let probe = prefix + candidateText + suffix
        let probeCandidateStart = probe.index(probe.startIndex, offsetBy: prefix.count)
        let probeCandidateEnd = probe.index(probeCandidateStart, offsetBy: candidateText.count)
        return isDetectedTime(
            candidateRange: probeCandidateStart..<probeCandidateEnd,
            among: Self.detectedRanges(in: probe, using: dateDetector),
            in: probe
        )
    }

    private static func detectedRanges(in text: String, using dateDetector: NSDataDetector) -> [Range<String.Index>] {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return dateDetector.matches(in: text, options: [], range: nsRange).compactMap { dateMatch in
            guard dateMatch.date != nil else { return nil }
            return Range(dateMatch.range, in: text)
        }
    }

    private func isDetectedTime(
        candidateRange: Range<String.Index>,
        among detectedRanges: [Range<String.Index>],
        in text: String
    ) -> Bool {
        detectedRanges.contains { detectedRange in
            if detectedRange == candidateRange,
               hasWhitespaceSeparatedFollowingDetection(
                   after: detectedRange,
                   among: detectedRanges,
                   in: text
               ) {
                return false
            }

            // Accept explicit time context such as "at 2.30" while rejecting bare date-parser guesses like "2.23 yesterday".
            return detectedRange.contains(candidateRange.lowerBound)
                && (detectedRange.upperBound == candidateRange.upperBound
                    || detectedRange.lowerBound < candidateRange.lowerBound)
        }
    }

    private func hasWhitespaceSeparatedFollowingDetection(
        after detectedRange: Range<String.Index>,
        among detectedRanges: [Range<String.Index>],
        in text: String
    ) -> Bool {
        detectedRanges.contains { followingRange in
            guard followingRange.lowerBound >= detectedRange.upperBound,
                  followingRange != detectedRange else {
                return false
            }
            return text[detectedRange.upperBound..<followingRange.lowerBound].allSatisfy(\.isWhitespace)
        }
    }
}
