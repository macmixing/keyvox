import Foundation
import KeyVoxLinguistics

public struct ListPatternDetection {
    public let run: [ListPatternMarker]

    public init(run: [ListPatternMarker]) {
        self.run = run
    }
}

public struct ListPatternRunSelector {
    private enum CadenceGuard {
        static let maximumWordsBetweenAdjacentMarkers = 70
        static let maximumCharactersBetweenAdjacentMarkers = 500
        static let maximumSentenceBoundariesBetweenAdjacentMarkers = 2
        static let sentenceBoundaryCharacterSet = CharacterSet(charactersIn: ".!?")
        static let maximumWordsForAmbiguousTwoItemFirstContent = 10
        static let maximumCharactersForAmbiguousTwoItemFirstContent = 80
        static let ambiguousOpeningTokenCheckLimit = 2
    }

    private static let numberLabelWord = "number"

    public init() {}

    public func selectDetection(
        from markers: [ListPatternMarker],
        in text: String,
        languageCode: String?
    ) -> ListPatternDetection? {
        if let bestRun = bestMonotonicRun(from: markers, in: text, languageCode: languageCode), bestRun.count >= 2 {
            return ListPatternDetection(run: bestRun)
        }
        return nil
    }

    private func bestMonotonicRun(
        from markers: [ListPatternMarker],
        in text: String,
        languageCode: String?
    ) -> [ListPatternMarker]? {
        guard !markers.isEmpty else { return nil }
        let nsText = text as NSString

        // Intentionally require consecutive numbering for detected lists.
        // Supporting skipped numbering (for example 1, 2, 4) created too many
        // prose false positives for too little real-world value.
        var bestEndingAt = Array(repeating: [ListPatternMarker](), count: markers.count)

        for i in markers.indices {
            var bestForCurrent: [ListPatternMarker] = [markers[i]]
            for j in 0..<i where markers[i].number == markers[j].number + 1 {
                let previousRun = bestEndingAt[j]
                guard !previousRun.isEmpty else { continue }
                let candidate = previousRun + [markers[i]]
                if shouldPrefer(run: candidate, over: bestForCurrent, in: nsText, languageCode: languageCode) {
                    bestForCurrent = candidate
                }
            }
            bestEndingAt[i] = bestForCurrent
        }

        var best: [ListPatternMarker] = []
        for run in bestEndingAt where shouldPrefer(run: run, over: best, in: nsText, languageCode: languageCode) {
            best = run
        }

        guard best.count >= 2 else { return nil }
        guard isCredibleRunStart(run: best, in: nsText) else { return nil }
        let repeatedLabelRanges = sameWordLabelRanges(run: best, in: nsText)
        if let repeatedLabelRanges, !isNumberLabel(repeatedLabelRanges, in: nsText) {
            return nil
        }
        guard hasNoCredibleTrailingSkippedMarkers(after: best, from: markers, in: nsText, languageCode: languageCode) else {
            return nil
        }
        guard hasCredibleAmbiguousTwoItemSpokenContent(run: best, in: nsText, languageCode: languageCode) else { return nil }
        guard hasCredibleRunCadence(run: best, in: nsText, languageCode: languageCode) else { return nil }
        guard let repeatedLabelRanges else { return best }
        return zip(best, repeatedLabelRanges).map { marker, labelRange in
            ListPatternMarker(
                number: marker.number,
                markerTokenStart: marker.markerTokenStart,
                contentStart: marker.contentStart,
                labelStart: labelRange.location
            )
        }
    }

    // Runs that start above "1" are far more likely to be incidental prose
    // (e.g. "step 3") unless the first marker starts at a strong boundary.
    private func isCredibleRunStart(run: [ListPatternMarker], in nsText: NSString) -> Bool {
        guard let first = run.first else { return false }
        guard first.number > 1 else { return true }
        return markerHasBoundaryBefore(first, in: nsText)
    }

    // A word repeated before every marker labels it. A spoken "number" label
    // leaves the text with its marker; any other label leaves the text as
    // spoken. Either way the label is never stranded at the end of an item.
    private func sameWordLabelRanges(run: [ListPatternMarker], in nsText: NSString) -> [NSRange]? {
        var labelRanges: [NSRange] = []
        var labelWords = Set<String>()
        for marker in run {
            guard let wordRange = ListPatternMarkerBounds.precedingWordRange(before: marker.labelStart, in: nsText) else {
                return nil
            }
            labelRanges.append(wordRange)
            labelWords.insert(nsText.substring(with: wordRange).lowercased())
        }
        return labelWords.count == 1 ? labelRanges : nil
    }

    private func isNumberLabel(_ labelRanges: [NSRange], in nsText: NSString) -> Bool {
        guard let labelRange = labelRanges.first else { return false }
        return nsText.substring(with: labelRange).lowercased() == Self.numberLabelWord
    }

    private func hasCredibleAmbiguousTwoItemSpokenContent(
        run: [ListPatternMarker],
        in nsText: NSString,
        languageCode: String?
    ) -> Bool {
        guard run.count == 2 else { return true }

        let explicitDelimiters = run.map { markerHasExplicitDelimiter($0, in: nsText, languageCode: languageCode) }
        guard !explicitDelimiters.allSatisfy({ $0 }) else { return true }

        guard run[1].markerTokenStart > run[0].contentStart else { return false }
        let firstItemRange = NSRange(
            location: run[0].contentStart,
            length: run[1].markerTokenStart - run[0].contentStart
        )
        let firstItemText = nsText.substring(with: firstItemRange).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !firstItemText.isEmpty else { return false }

        let wordCount = firstItemText.split { $0.isWhitespace || $0.isNewline }.count
        if wordCount > CadenceGuard.maximumWordsForAmbiguousTwoItemFirstContent {
            return false
        }

        if firstItemText.count > CadenceGuard.maximumCharactersForAmbiguousTwoItemFirstContent {
            return false
        }

        guard hasCredibleAmbiguousItemOpening(firstItemText) else {
            return false
        }

        guard hasCredibleAmbiguousTwoItemPhraseShape(firstItemText) else {
            return false
        }

        return true
    }

    private func hasNoCredibleTrailingSkippedMarkers(
        after run: [ListPatternMarker],
        from markers: [ListPatternMarker],
        in nsText: NSString,
        languageCode: String?
    ) -> Bool {
        guard let last = run.last else { return true }
        guard run.count == 2 else { return true }
        let hasAmbiguousMarker = run.contains {
            !markerHasExplicitDelimiter($0, in: nsText, languageCode: languageCode)
        }
        guard hasAmbiguousMarker else { return true }

        // Intentionally reject a shorter consecutive run when a nearby later
        // marker skips ahead (for example 1, 2, 4). We no longer support
        // skipped numbering, so a trailing skipped marker should invalidate
        // detection instead of being silently absorbed into commentary.
        for marker in markers where marker.markerTokenStart > last.markerTokenStart {
            guard marker.number > last.number + 1 else { continue }
            if isCredibleAdjacentMarkerCadence(from: last, to: marker, in: nsText) {
                return false
            }
        }

        return true
    }

    private func hasCredibleAmbiguousItemOpening(_ text: String) -> Bool {
        if looksLikeAmbiguousEmailOrDomainItem(text) {
            return true
        }

        let nsText = text as NSString
        var inspectedTokenCount = 0
        for token in TextLinguistics.analyze(text, grouping: .namedPhrases).tokens {
            let word = nsText.substring(with: token.range)
            guard word.rangeOfCharacter(from: .letters) != nil else { continue }
            inspectedTokenCount += 1
            if lexicalClassCountsAsContent(token.role) { return true }
            if inspectedTokenCount >= CadenceGuard.ambiguousOpeningTokenCheckLimit { break }
        }
        return false
    }

    private func hasCredibleAmbiguousTwoItemPhraseShape(_ text: String) -> Bool {
        guard !containsSentenceBoundaryPunctuation(text) else {
            return false
        }

        let nsText = text as NSString
        let lexicalTags = TextLinguistics.analyze(text, grouping: .namedPhrases).tokens.compactMap { token -> LexicalRole? in
            guard nsText.substring(with: token.range).rangeOfCharacter(from: .letters) != nil else { return nil }
            return token.role
        }

        guard lexicalTags.count > 1 else { return true }
        return !lexicalTags.dropFirst().contains(.pronoun)
    }

    private func looksLikeAmbiguousEmailOrDomainItem(_ text: String) -> Bool {
        let collapsed = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else { return false }

        let punctuationStripped = collapsed
            .replacingOccurrences(
                of: #"[\"'”’\)\]\}]*[.,;:!?…]+[\"'”’\)\]\}]*$"#,
                with: "",
                options: .regularExpression
            )
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let emailLikePattern =
            #"(?i)^(?:[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}|[A-Z0-9._%+'\-]+(?:\s+[A-Z0-9._%+'\-]+){0,3}\s+at\s+[A-Z0-9\-]+(?:\.[A-Z0-9\-]+)+)$"#
        if punctuationStripped.range(of: emailLikePattern, options: .regularExpression) != nil {
            return true
        }

        return WebsiteNormalizer.isCompactDomainToken(punctuationStripped)
    }

    private func containsSentenceBoundaryPunctuation(_ text: String) -> Bool {
        let sentenceBoundaryPattern = #"[!?]|(?:^|[A-Z0-9])\.(?:\s|$)"#
        return text.range(of: sentenceBoundaryPattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private func lexicalClassCountsAsContent(_ tag: LexicalRole?) -> Bool {
        switch tag {
        case .noun, .verb, .adjective, .adverb, .otherWord, .classifier, .idiom:
            return true
        default:
            return false
        }
    }

    // Prevent list detection from stretching across long prose spans between
    // markers. For 3+ item runs, allow the cadence to recover after one long
    // first item if later adjacent markers confirm the list flow.
    private func hasCredibleRunCadence(
        run: [ListPatternMarker],
        in nsText: NSString,
        languageCode: String?
    ) -> Bool {
        guard run.count >= 2 else { return true }

        let pairCadence = zip(run, run.dropFirst()).map { previous, next in
            !looksLikeVersionSeparatorGap(
                from: previous,
                to: next,
                in: nsText,
                languageCode: languageCode
            ) && !looksLikeLocalizedDecimalSpan(
                from: previous,
                to: next,
                in: nsText,
                languageCode: languageCode
            ) && isCredibleAdjacentMarkerCadence(
                from: previous,
                to: next,
                in: nsText,
                limitsSentenceBoundaries: !areClearlySpokenMarkers(previous, next, in: nsText, languageCode: languageCode)
            )
        }

        if pairCadence.allSatisfy({ $0 }) {
            return true
        }

        guard run.count >= 3 else {
            return false
        }

        // Allow a single overlong first item if the remaining adjacent pairs
        // continue with normal list cadence (e.g. "1. <long item> 2. short 3. short").
        guard pairCadence.indices.contains(0), pairCadence[0] == false else {
            return false
        }
        return pairCadence.dropFirst().allSatisfy { $0 }
    }

    // A number that opens its own sentence and is followed by its delimiter marks an item
    // clearly, so the item before it may hold as many sentences as the speaker needs.
    private func areClearlySpokenMarkers(
        _ previous: ListPatternMarker,
        _ next: ListPatternMarker,
        in nsText: NSString,
        languageCode: String?
    ) -> Bool {
        [previous, next].allSatisfy { marker in
            markerHasBoundaryBefore(marker, in: nsText) &&
                markerHasExplicitDelimiter(marker, in: nsText, languageCode: languageCode)
        }
    }

    private func isCredibleAdjacentMarkerCadence(
        from previous: ListPatternMarker,
        to next: ListPatternMarker,
        in nsText: NSString,
        limitsSentenceBoundaries: Bool = true
    ) -> Bool {
        guard next.markerTokenStart > previous.contentStart else { return false }

        let gapRange = NSRange(location: previous.contentStart, length: next.markerTokenStart - previous.contentStart)
        let gapText = nsText.substring(with: gapRange).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !gapText.isEmpty else { return true }

        let wordCount = gapText.split { $0.isWhitespace || $0.isNewline }.count
        let characterCount = gapText.count
        let sentenceBoundaryCount = gapText.unicodeScalars.reduce(into: 0) { count, scalar in
            if CadenceGuard.sentenceBoundaryCharacterSet.contains(scalar) {
                count += 1
            }
        }

        if limitsSentenceBoundaries,
           sentenceBoundaryCount > CadenceGuard.maximumSentenceBoundariesBetweenAdjacentMarkers {
            return false
        }
        if wordCount > CadenceGuard.maximumWordsBetweenAdjacentMarkers {
            return false
        }
        if characterCount > CadenceGuard.maximumCharactersBetweenAdjacentMarkers {
            return false
        }
        return true
    }

    private func looksLikeVersionSeparatorGap(
        from previous: ListPatternMarker,
        to next: ListPatternMarker,
        in nsText: NSString,
        languageCode: String?
    ) -> Bool {
        guard next.markerTokenStart > previous.contentStart else { return false }
        guard !markerHasExplicitDelimiter(previous, in: nsText, languageCode: languageCode) else { return false }
        guard !markerHasExplicitDelimiter(next, in: nsText, languageCode: languageCode) else { return false }

        let gapRange = NSRange(location: previous.contentStart, length: next.markerTokenStart - previous.contentStart)
        let gapText = nsText.substring(with: gapRange)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !gapText.isEmpty else { return false }

        let tokenPattern = #"\p{L}+(?:-\p{L}+)?|\d+|[.·]"#
        let tokenRegex = try? NSRegularExpression(pattern: tokenPattern, options: [])
        let fullRange = NSRange(location: 0, length: (gapText as NSString).length)
        let tokenMatches = tokenRegex?.matches(in: gapText, options: [], range: fullRange) ?? []
        guard tokenMatches.count >= 3 else { return false }

        let analysis = TextLinguistics.analyze(gapText, languageCode: languageCode)

        struct VersionGapToken {
            let text: String
            let isNumeric: Bool
            let isConnectorSymbol: Bool
        }

        let tokens: [VersionGapToken] = tokenMatches.compactMap { match -> VersionGapToken? in
            let tokenRange = match.range
            guard tokenRange.location != NSNotFound else { return nil }
            guard Range(tokenRange, in: gapText) != nil else { return nil }
            let tokenText = (gapText as NSString).substring(with: tokenRange)
            let lexicalTag = analysis.token(atUTF16Offset: tokenRange.location)?.role
            let isNumeric =
                lexicalTag == .number ||
                lexicalTag == .ordinal ||
                Int(tokenText) != nil ||
                ListPatternMarkerParser.parseLocalizedNumberValue(tokenText, languageCode: languageCode) != nil
            let isConnectorSymbol = tokenText == "." || tokenText == "·"
            return VersionGapToken(
                text: tokenText,
                isNumeric: isNumeric,
                isConnectorSymbol: isConnectorSymbol
            )
        }

        guard let firstConnector = tokens.first, let lastConnector = tokens.last else { return false }
        guard !firstConnector.isNumeric, !lastConnector.isNumeric else { return false }
        guard firstConnector.text == lastConnector.text else { return false }

        let middleTokens = tokens.dropFirst().dropLast()
        guard !middleTokens.isEmpty else { return false }
        guard middleTokens.contains(where: \.isNumeric) else { return false }

        return middleTokens.allSatisfy { token in
            token.isNumeric || token.isConnectorSymbol || token.text == firstConnector.text
        }
    }

    private func looksLikeLocalizedDecimalSpan(
        from previous: ListPatternMarker,
        to next: ListPatternMarker,
        in nsText: NSString,
        languageCode: String?
    ) -> Bool {
        guard next.markerTokenStart > previous.markerTokenStart else { return false }
        guard !markerHasExplicitDelimiter(previous, in: nsText, languageCode: languageCode) else { return false }
        guard !markerHasExplicitDelimiter(next, in: nsText, languageCode: languageCode) else { return false }

        let spanEnd = ListPatternMarkerBounds.markerTokenEnd(for: next, in: nsText)
        guard spanEnd > previous.markerTokenStart else { return false }

        let span = nsText
            .substring(with: NSRange(location: previous.markerTokenStart, length: spanEnd - previous.markerTokenStart))
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !span.isEmpty else { return false }

        return ListPatternMarkerParser.parsesLocalizedFractionalNumber(span, languageCode: languageCode)
    }

    private func shouldPrefer(
        run candidate: [ListPatternMarker],
        over existing: [ListPatternMarker],
        in nsText: NSString,
        languageCode: String?
    ) -> Bool {
        guard !candidate.isEmpty else { return false }
        guard !existing.isEmpty else { return true }

        if candidate.count != existing.count {
            return candidate.count > existing.count
        }

        let candidateStrength = runStrength(candidate, in: nsText, languageCode: languageCode)
        let existingStrength = runStrength(existing, in: nsText, languageCode: languageCode)
        if candidateStrength != existingStrength {
            return candidateStrength > existingStrength
        }

        let candidateStart = candidate.first?.markerTokenStart ?? 0
        let existingStart = existing.first?.markerTokenStart ?? 0
        return candidateStart > existingStart
    }

    private func runStrength(_ run: [ListPatternMarker], in nsText: NSString, languageCode: String?) -> Int {
        guard !run.isEmpty else { return 0 }

        var score = run.reduce(0) { partial, marker in
            var score = partial
            if markerHasExplicitDelimiter(marker, in: nsText, languageCode: languageCode) { score += 2 }
            if markerHasBoundaryBefore(marker, in: nsText) { score += 1 }
            return score
        }

        // Intentionally favor contiguous counting only. Skipped numbering was
        // removed because it made prose/list ambiguity much harder to control.
        for index in 1..<run.count {
            let delta = run[index].number - run[index - 1].number
            if delta == 1 {
                score += 2
            }
        }

        return score
    }

    private func markerHasExplicitDelimiter(
        _ marker: ListPatternMarker,
        in nsText: NSString,
        languageCode: String?
    ) -> Bool {
        let spanLength = max(0, marker.contentStart - marker.markerTokenStart)
        guard spanLength > 0 else { return false }
        let span = nsText.substring(with: NSRange(location: marker.markerTokenStart, length: spanLength))
        return ListPatternMarkerParser.hasExplicitDelimitedMarkerPrefix(in: span, languageCode: languageCode)
    }

    private func markerHasBoundaryBefore(_ marker: ListPatternMarker, in nsText: NSString) -> Bool {
        guard marker.markerTokenStart > 0 else { return true }
        let prefix = nsText.substring(to: marker.markerTokenStart)
        let boundaryPattern = #"(?:^|[\n\r]|[.!?:;])\s*$"#
        return prefix.range(of: boundaryPattern, options: .regularExpression) != nil
    }

}
