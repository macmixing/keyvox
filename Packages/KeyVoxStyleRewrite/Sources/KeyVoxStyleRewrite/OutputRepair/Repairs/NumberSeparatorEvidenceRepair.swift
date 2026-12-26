import Foundation
import NaturalLanguage

struct NumberSeparatorEvidenceRepair {
    private enum CandidateKind {
        case time
        case decimal
        case ambiguous
    }

    /// An amount after a currency symbol is a price, never a time.
    private static let dotSeparatedCandidatePattern = "(?<!\(CurrencyUnits.symbolPattern))" + #"(?<![\w.])([1-9]|1[0-2])\.([0-5][0-9])(?![\w]|\.[\w])"#
    private static let strongSentenceTerminalExpression = try? NSRegularExpression(
        pattern: #"^\p{Sentence_Break=STerm}"#
    )

    private static let maximumInterveningWordTokenCount = 4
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
                  !isStrongSentenceTerminatingCandidate(match: match, in: nsText as String) else {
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
        guard tokens.count >= 3 else { return text }

        var edits: [(Range<String.Index>, String)] = []
        var index = 0
        while index + 2 < tokens.count {
            guard let major = RepairNumberParsing.numericValue(for: tokens[index]),
                  RepairNumberParsing.isSpellOutDecimalSeparator(tokens[index + 1]),
                  RepairNumberParsing.isNumberRunSeparator(between: tokens[index], and: tokens[index + 1], in: text),
                  !NumberEvidenceRunAnalysis.isRepeatedCount(at: index, in: tokens) else {
                index += 1
                continue
            }

            var minorDigits: [Int] = []
            var endIndex = index + 2
            while endIndex < tokens.count,
                  let digit = RepairNumberParsing.numericValue(for: tokens[endIndex]),
                  digit >= 0,
                  digit < RepairNumberParsing.apStyleNumeralLowerBound,
                  RepairNumberParsing.isNumberRunSeparator(between: tokens[endIndex - 1], and: tokens[endIndex], in: text) {
                minorDigits.append(digit)
                endIndex += 1
            }

            guard !minorDigits.isEmpty else {
                index += 1
                continue
            }

            let range = tokens[index].range.lowerBound..<tokens[endIndex - 1].range.upperBound
            let minor = minorDigits.map(String.init).joined()
            edits.append((range, "\(major).\(minor)"))
            index = endIndex
        }

        guard !edits.isEmpty else { return text }

        var repaired = text
        for edit in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            repaired.replaceSubrange(edit.0, with: edit.1)
        }
        return repaired
    }

    private func numericSeparatorEvidence(in text: String) -> (
        decimalSeparatedRuns: Set<String>,
        timeSeparatedRuns: Set<String>
    ) {
        var decimalSeparatedRuns = spokenDecimalRuns(in: text)
        var timeSeparatedRuns: Set<String> = []

        RepairMatching.inspectingMatches(
            in: text,
            pattern: Self.dotSeparatedCandidatePattern,
            options: []
        ) { match, nsText in
            guard match.numberOfRanges == 3 else { return }
            let separatorRun = nsText.substring(with: match.range)
            switch candidateKind(match: match, in: nsText as String) {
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

    private func spokenDecimalRuns(in text: String) -> Set<String> {
        let tokens = RepairTokenization.wordTokens(in: text)
        guard tokens.count >= 3 else { return [] }

        var decimalRuns: Set<String> = []
        var index = 0
        while index + 2 < tokens.count {
            guard let major = RepairNumberParsing.numericValue(for: tokens[index]),
                  RepairNumberParsing.isSpellOutDecimalSeparator(tokens[index + 1]),
                  RepairNumberParsing.isNumberRunSeparator(between: tokens[index], and: tokens[index + 1], in: text),
                  !NumberEvidenceRunAnalysis.isRepeatedCount(at: index, in: tokens) else {
                index += 1
                continue
            }

            var minorDigits: [Int] = []
            var endIndex = index + 2
            while endIndex < tokens.count,
                  let digit = RepairNumberParsing.numericValue(for: tokens[endIndex]),
                  digit >= 0,
                  digit < RepairNumberParsing.apStyleNumeralLowerBound,
                  RepairNumberParsing.isNumberRunSeparator(between: tokens[endIndex - 1], and: tokens[endIndex], in: text) {
                minorDigits.append(digit)
                endIndex += 1
            }

            if minorDigits.isEmpty {
                index += 1
            } else {
                decimalRuns.insert("\(major).\(minorDigits.map(String.init).joined())")
                index = endIndex
            }
        }

        return decimalRuns
    }

    private func candidateKind(match: NSTextCheckingResult, in text: String) -> CandidateKind {
        guard let candidateRange = Range(match.range, in: text) else {
            return .decimal
        }

        if let dateDetector = Self.dateDetector,
           isDetectedTime(candidateRange: candidateRange, in: text, using: dateDetector) {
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
        match: NSTextCheckingResult,
        in text: String
    ) -> Bool {
        guard let candidateRange = Range(match.range, in: text) else {
            return false
        }

        return isStrongSentenceTerminatingCandidate(candidateRange: candidateRange, in: text)
    }

    private func isStrongSentenceTerminatingCandidate(
        candidateRange: Range<String.Index>,
        in text: String
    ) -> Bool {
        let sentenceTokenizer = NLTokenizer(unit: .sentence)
        sentenceTokenizer.string = text
        let sentenceRange = sentenceTokenizer.tokenRange(at: candidateRange.lowerBound)

        let trailingTokens = RepairTokenization.wordTokens(in: text).filter {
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
        in text: String
    ) -> Bool? {
        let sentenceTokenizer = NLTokenizer(unit: .sentence)
        sentenceTokenizer.string = text
        let sentenceRange = sentenceTokenizer.tokenRange(at: candidateRange.lowerBound)
        let tokens = taggedTokens(text)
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
        in text: String,
        using dateDetector: NSDataDetector
    ) -> Bool {
        let tokens = RepairTokenization.wordTokens(in: text)
        let precedingTokens = tokens.filter { $0.range.upperBound <= candidateRange.lowerBound }
        guard !precedingTokens.isEmpty else { return false }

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
                in: text,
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
        in text: String,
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
            in: probe,
            using: dateDetector
        )
    }

    private func isDetectedTime(
        candidateRange: Range<String.Index>,
        in text: String,
        using dateDetector: NSDataDetector
    ) -> Bool {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let detectedRanges: [Range<String.Index>] = dateDetector.matches(
            in: text,
            options: [],
            range: nsRange
        ).compactMap { dateMatch in
            guard dateMatch.date != nil else { return nil }
            return Range(dateMatch.range, in: text)
        }

        return detectedRanges.contains { detectedRange in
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
