import Foundation

struct AddressFactRepair {
    private struct SourceAddressEvidence {
        let number: String
        let suffixEdits: [(Range<String.Index>, String)]
    }

    private struct SourceAddressNumber {
        let suffixStartIndex: Int
        let value: Int
    }

    private struct SourceAddressEvidenceCandidate {
        let evidence: SourceAddressEvidence
        let sourceSuffixLength: Int
    }

    /// Words around a changed address that the detector gets to see. The whole text would cost as much for every
    /// clock time as the rest of the repair together.
    private static let detectionReach = 12

    private static let addressDetector: NSDataDetector? = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.address.rawValue
    )

    func repair(original: String, rewritten: String) -> String {
        let originalTokens = RepairTokenization.taggedTokens(in: original)
        let rewrittenWordTokens = RepairTokenization.wordTokens(in: rewritten)
        guard !originalTokens.isEmpty, !rewrittenWordTokens.isEmpty else { return rewritten }

        var edits: [(Range<String.Index>, String)] = []
        let ordinals = OrdinalValueCache()
        lazy var sourceNumbers = sourceAddressNumbers(in: originalTokens)

        for addressRange in detectedAddressRanges(in: rewritten) {
            let addressTokens = rewrittenWordTokens.filter { addressRange.overlaps($0.range) }
            guard addressTokens.count > 1,
                  let leadingToken = addressTokens.first,
                  leadingToken.text.allSatisfy(\.isNumber),
                  let sourceEvidence = sourceAddressEvidence(
                    beforeSuffix: Array(addressTokens.dropFirst()),
                    in: originalTokens,
                    numbers: sourceNumbers,
                    ordinals: ordinals
                  ),
                  sourceEvidence.number != leadingToken.text || !sourceEvidence.suffixEdits.isEmpty else {
                continue
            }

            let candidateEdits = [(leadingToken.range, sourceEvidence.number)] + sourceEvidence.suffixEdits
            guard detectsAddress(applying: candidateEdits, at: leadingToken.range, in: rewritten, tokens: rewrittenWordTokens) else {
                continue
            }
            edits.append(contentsOf: candidateEdits)
        }

        for timeMatch in timeMatches(in: rewritten) {
            guard let timeRange = Range(timeMatch.range, in: rewritten),
                  let suffixStart = rewrittenWordTokens.firstIndex(where: { $0.range.lowerBound >= timeRange.upperBound }) else {
                continue
            }

            let followingTokens = rewrittenWordTokens[suffixStart...].prefix(4)
            for suffixLength in stride(from: followingTokens.count, through: 1, by: -1) {
                let suffix = Array(followingTokens.prefix(suffixLength))
                guard let sourceEvidence = sourceAddressEvidence(
                    beforeSuffix: suffix,
                    in: originalTokens,
                    numbers: sourceNumbers,
                    ordinals: ordinals
                ) else {
                    continue
                }

                let candidateEdits = [(timeRange, sourceEvidence.number)] + sourceEvidence.suffixEdits
                guard detectsAddress(applying: candidateEdits, at: timeRange, in: rewritten, tokens: rewrittenWordTokens) else {
                    continue
                }
                edits.append(contentsOf: candidateEdits)
                break
            }
        }

        guard !edits.isEmpty else { return rewritten }

        var repaired = rewritten
        for edit in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            repaired.replaceSubrange(edit.0, with: edit.1)
        }
        return repaired
    }

    private func detectedAddressRanges(in text: String) -> [Range<String.Index>] {
        guard let addressDetector = Self.addressDetector else { return [] }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return addressDetector
            .matches(in: text, options: [], range: nsRange)
            .compactMap { Range($0.range, in: text) }
    }

    /// Whether the edits, the first of which replaces `numberRange`, leave an address there.
    private func detectsAddress(
        applying edits: [(Range<String.Index>, String)],
        at numberRange: Range<String.Index>,
        in text: String,
        tokens: [RepairWordToken]
    ) -> Bool {
        let end = edits.map(\.0.upperBound).max() ?? numberRange.upperBound
        guard let first = tokens.firstIndex(where: { $0.range.upperBound > numberRange.lowerBound }),
              let last = tokens[first...].firstIndex(where: { $0.range.upperBound >= end }) else {
            return false
        }
        let start = tokens[max(tokens.startIndex, first - Self.detectionReach)].range.lowerBound
        let stop = tokens[min(tokens.endIndex - 1, last + Self.detectionReach)].range.upperBound

        let leadingText = text[start..<numberRange.lowerBound]
        var candidate = String(leadingText)
        var position = numberRange.lowerBound
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound < $1.0.lowerBound }) {
            candidate += text[position..<range.lowerBound] + replacement
            position = range.upperBound
        }
        candidate += text[position..<stop]

        let numberStart = candidate.index(candidate.startIndex, offsetBy: leadingText.count)
        return detectedAddressRanges(in: candidate).contains { $0.contains(numberStart) }
    }

    private func timeMatches(in text: String) -> [NSTextCheckingResult] {
        guard let regex = try? NSRegularExpression(pattern: #"\b\d{1,2}:\d{2}\b"#) else {
            return []
        }
        return regex.matches(in: text, options: [], range: NSRange(text.startIndex..<text.endIndex, in: text))
    }

    /// Every place in the source where a suffix could follow an address number.
    private func sourceAddressNumbers(in sourceTokens: [RepairTaggedToken]) -> [SourceAddressNumber] {
        sourceTokens.indices.compactMap { suffixStartIndex in
            parsedAddressNumber(endingBefore: suffixStartIndex, in: sourceTokens).map {
                SourceAddressNumber(suffixStartIndex: suffixStartIndex, value: $0)
            }
        }
    }

    private func sourceAddressEvidence(
        beforeSuffix suffix: [RepairWordToken],
        in sourceTokens: [RepairTaggedToken],
        numbers: [SourceAddressNumber],
        ordinals: OrdinalValueCache
    ) -> SourceAddressEvidence? {
        guard !suffix.isEmpty else { return nil }

        var candidates: [SourceAddressEvidenceCandidate] = []

        for number in numbers {
            let suffixStartIndex = number.suffixStartIndex
            let maximumSuffixLength = min(suffix.count + 2, sourceTokens.count - suffixStartIndex)
            guard suffix.count <= maximumSuffixLength else { continue }

            for sourceSuffixLength in suffix.count...maximumSuffixLength {
                let sourceSuffix = sourceTokens[suffixStartIndex..<(suffixStartIndex + sourceSuffixLength)]
                guard let suffixEdits = suffixEdits(
                    sourceSuffix: Array(sourceSuffix),
                    rewrittenSuffix: suffix,
                    ordinals: ordinals
                ) else {
                    continue
                }
                let evidence = SourceAddressEvidence(number: String(number.value), suffixEdits: suffixEdits)
                candidates.append(SourceAddressEvidenceCandidate(evidence: evidence, sourceSuffixLength: sourceSuffixLength))
            }
        }

        return candidates
            .sorted {
                if $0.evidence.suffixEdits.count != $1.evidence.suffixEdits.count {
                    return $0.evidence.suffixEdits.count < $1.evidence.suffixEdits.count
                }
                return $0.sourceSuffixLength > $1.sourceSuffixLength
            }
            .first?
            .evidence
    }

    private func suffixEdits(
        sourceSuffix: [RepairTaggedToken],
        rewrittenSuffix: [RepairWordToken],
        ordinals: OrdinalValueCache
    ) -> [(Range<String.Index>, String)]? {
        var edits: [(Range<String.Index>, String)] = []
        var sourceIndex = sourceSuffix.startIndex
        var rewrittenIndex = rewrittenSuffix.startIndex

        while sourceIndex < sourceSuffix.endIndex, rewrittenIndex < rewrittenSuffix.endIndex {
            let sourceToken = sourceSuffix[sourceIndex]
            let rewrittenToken = rewrittenSuffix[rewrittenIndex]
            if sourceToken.token.normalized == rewrittenToken.normalized {
                if let sourceOrdinal = ordinals.value(for: sourceToken.token.text),
                   let replacement = RepairNumberParsing.ordinalString(for: sourceOrdinal),
                   rewrittenToken.text != replacement {
                    edits.append((rewrittenToken.range, replacement))
                }
                sourceIndex += 1
                rewrittenIndex += 1
                continue
            }

            guard ordinals.value(for: rewrittenToken.text) != nil,
                  let sourceOrdinalRun = sourceOrdinalRun(startingAt: sourceIndex, in: sourceSuffix, ordinals: ordinals),
                  let replacement = RepairNumberParsing.ordinalString(for: sourceOrdinalRun.value) else {
                return nil
            }
            edits.append((rewrittenToken.range, replacement))
            sourceIndex = sourceOrdinalRun.endIndex
            rewrittenIndex += 1
        }

        guard sourceIndex == sourceSuffix.endIndex, rewrittenIndex == rewrittenSuffix.endIndex else { return nil }
        return edits
    }

    private func sourceOrdinalRun(
        startingAt startIndex: Int,
        in sourceSuffix: [RepairTaggedToken],
        ordinals: OrdinalValueCache
    ) -> (value: Int, endIndex: Int)? {
        let maximumEndIndex = min(sourceSuffix.endIndex, startIndex + 3)
        guard startIndex < maximumEndIndex else { return nil }

        for endIndex in stride(from: maximumEndIndex, through: startIndex + 1, by: -1) {
            let text = sourceSuffix[startIndex..<endIndex]
                .map(\.token.text)
                .joined(separator: " ")
            guard let value = ordinals.value(for: text) else {
                continue
            }
            return (value, endIndex)
        }

        return nil
    }

    private func parsedAddressNumber(endingBefore endIndex: Int, in tokens: [RepairTaggedToken]) -> Int? {
        guard endIndex > 0 else { return nil }
        let lowerBound = max(0, endIndex - 6)

        for startIndex in stride(from: lowerBound, through: endIndex - 1, by: 1) {
            let candidateTokens = Array(tokens[startIndex..<endIndex])
            guard candidateTokens.allSatisfy(RepairNumberParsing.isNumericToken) else { continue }
            guard let value = parsedAddressNumber(from: candidateTokens), value >= 10 else { continue }
            return value
        }

        return nil
    }

    private func parsedAddressNumber(from tokens: [RepairTaggedToken]) -> Int? {
        let tokenTexts = tokens.map(\.token.text)

        if tokenTexts.allSatisfy({ $0.allSatisfy(\.isNumber) }) {
            return Int(tokenTexts.joined())
        }

        if let value = SpokenWholeNumber.value(of: tokenTexts) {
            return value
        }

        if let digitSequence = RepairNumberParsing.parsedDigitSequence(from: tokenTexts) {
            return digitSequence
        }

        if tokens.count > 1 {
            for splitIndex in 1..<tokens.count {
                let leadingText = tokenTexts[..<splitIndex].joined(separator: " ")
                let trailingText = tokenTexts[splitIndex...].joined(separator: " ")
                guard let leadingValue = RepairNumberParsing.parsedSpellOutInteger(leadingText),
                      let trailingValue = RepairNumberParsing.parsedSpellOutInteger(trailingText),
                      (1...99).contains(leadingValue),
                      (0...99).contains(trailingValue) else {
                    continue
                }
                return (leadingValue * 100) + trailingValue
            }
        }

        return nil
    }
}
