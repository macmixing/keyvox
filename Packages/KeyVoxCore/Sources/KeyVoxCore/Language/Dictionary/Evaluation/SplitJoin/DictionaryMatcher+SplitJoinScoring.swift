import Foundation
import KeyVoxPronunciation

private enum SplitJoinScoringConstants {
    static let singleLetterTailLaneFirstTokenLength = 1
    static let singleLetterTailLaneMinimumSecondTokenLength = 4
    static let singleLetterTailLaneTextSimilarityMinimum = 0.62
    static let singleLetterTailLanePhoneticSimilarityMinimum = 0.98
    static let singleLetterTailLaneThreshold = 0.78

    static let possessiveStylizedBonus = 0.04
    static let pluralSplitJoinBonus = 0.06
    static let anchoredStylizedBonus = 0.06

    static let pluralSplitJoinPhoneticMinimum = 0.95
    static let pluralSplitJoinThreshold = 0.84

    static let stylizedStrongTextMinimum = 0.80
    static let stylizedStrongBlendedMinimum = 0.70
    static let stylizedStrongThreshold = 0.74

    static let stylizedModerateTextMinimum = 0.68
    static let stylizedModerateBlendedMinimum = 0.62
    static let stylizedModerateThreshold = 0.62

    static let stylizedAnchoredTextMinimum = 0.40
    static let stylizedAnchoredPhoneticMinimum = 0.60
    static let stylizedAnchoredBlendedMinimum = 0.48
    static let stylizedAnchoredThreshold = 0.44
    static let stylizedAnchoredTailGuardMinimumSimilarity = 0.55
    static let stylizedAnchoredTailGuardMinimumPhoneticLength = 2
    static let numericShortTokenTextMinimum = 0.80
    static let numericShortTokenPhoneticMinimum = 0.70

    static let blendedTextWeight = 0.6
    static let blendedPhoneticWeight = 0.4
}

extension DictionaryMatcher {
    func proposeSplitJoinReplacement(
        start: Int,
        tokens: [Token],
        text: String,
        stats: inout DebugStats
    ) -> ProposedReplacement? {
        let end = start + 2
        guard end <= tokens.count else { return nil }
        guard let oneTokenEntryIndex = entryIndexesByTokenCount[1] else { return nil }

        stats.attempted += 1

        let window = Array(tokens[start..<end])
        if isLikelyDomainTokenSplit(window: window, text: text) {
            return nil
        }
        let forms = splitJoinForms(from: window)
        guard !forms.isEmpty else {
            stats.rejectedLowScore += 1
            return nil
        }

        let hasExactJoinCandidate = forms.contains { form in
            oneTokenEntryIndex.containsPhrase(form.normalized)
        }

        // Words of the sentence are no name that was split, unless together they spell one.
        if endsWithDeterminerOfNextWord(start..<end, tokens: tokens, text: text)
            || !hasExactJoinCandidate && window.allSatisfy(isGrammaticalWord) {
            stats.rejectedCommonWord += 1
            return nil
        }

        // Punctuation between the words marks a real boundary ("mix. Go"), so only an
        // exact dictionary join ("Mr. Beast" -> "MrBeast") may merge across it.
        if isPunctuationBoundarySplit(window: window, text: text), !hasExactJoinCandidate {
            stats.rejectedLowScore += 1
            return nil
        }

        let isDelimitedSingleLetterTailLane =
            (isExplicitHyphenDelimitedSplit(window: window, text: text)
                || isWhitespaceDelimitedSplit(window: window, text: text))
            && window[0].normalized.count == SplitJoinScoringConstants.singleLetterTailLaneFirstTokenLength
            && window[1].normalized.count >= SplitJoinScoringConstants.singleLetterTailLaneMinimumSecondTokenLength

        let containsShortToken =
            window[0].normalized.count < minimumSplitTokenLength
            || window[1].normalized.count < minimumSplitTokenLength
        var requiresContextualShortTokenEvidence = false
        if containsShortToken {
            let hasNumericShortToken = window.contains {
                DictionaryNumericTokens.isNumericToken($0.normalized)
            }
            let hasNumericShortTokenMatchEvidence = hasNumericShortToken
                && hasNumericShortTokenEvidence(
                    window: window,
                    forms: forms,
                    candidates: oneTokenEntryIndex.entries
                )
            if !hasExactJoinCandidate, !isDelimitedSingleLetterTailLane, !hasNumericShortTokenMatchEvidence {
                guard hasShortTokenSplitContext(start: start, end: end, tokens: tokens) else {
                    stats.rejectedShortToken += 1
                    return nil
                }
                requiresContextualShortTokenEvidence = true
            }
        }

        var best: Candidate?
        var secondBestScore = 0.0

        // No minimum similarity limits these scores, and the runner-up can still make the best one ambiguous,
        // so every entry is scored. What depends only on the window is worked out once.
        let observedPhonetics = forms.map { encoder.scoringSignature(for: $0.normalized, lexicon: lexicon) }
        let observedFallbacks = forms.map { encoder.fallbackSignature(for: $0.normalized) }
        let hasSingularizedForm = forms.contains(where: \.singularizedSecondToken)

        for candidate in oneTokenEntryIndex.entries {
            if requiresContextualShortTokenEvidence,
               !isStylizedSingleTokenEntry(candidate) {
                continue
            }

            guard hasWrittenSymbolEvidence(for: candidate, window: start..<end, tokens: tokens, text: text) else {
                continue
            }

            let candidateToken = candidate.tokens[0]
            // Only the singularized form asks whether the entry is a common word.
            let candidateIsCommonWord = hasSingularizedForm && lexicon.isCommonWord(candidateToken)

            // If either token already matches the single-token candidate exactly,
            // split-join must not consume its neighboring word.
            if window.contains(where: { $0.normalized == candidateToken }) {
                continue
            }
            if shouldRejectFuzzyStylizedSplitJoinPluralForm(window: window, candidate: candidate) {
                continue
            }

            for candidateText in candidate.matchingNormalizedPhrases {
                for (formIndex, form) in forms.enumerated() {
                    // An everyday entry uses plural-tail singularization only when the words spell it exactly.
                    if form.singularizedSecondToken && candidateIsCommonWord && form.normalized != candidateToken {
                        continue
                    }

                    let observedPhonetic = observedPhonetics[formIndex]
                    let score = scorer.score(
                        observedText: form.normalized,
                        observedPhonetic: observedPhonetic,
                        candidateText: candidateText,
                        candidatePhonetic: candidate.phoneticPhrase,
                        previousToken: start > 0 ? tokens[start - 1].normalized : nil,
                        nextToken: end < tokens.count ? tokens[end].normalized : nil
                    )
                    let fallbackPhoneticSimilarity = splitJoinStylizedFallbackPhoneticSimilarity(
                        observedNormalized: form.normalized,
                        observedPhonetic: observedPhonetic,
                        observedFallback: observedFallbacks[formIndex],
                        candidate: candidate
                    )
                    let phoneticDelta = max(0, fallbackPhoneticSimilarity - score.phonetic)
                    let adjustedBaseFinal = min(1.0, score.final + (scorer.phoneticWeight * phoneticDelta))
                    let possessiveStylizedBonus =
                        (form.replacementSuffix == "'s" && isStylizedSingleTokenEntry(candidate))
                        ? SplitJoinScoringConstants.possessiveStylizedBonus
                        : 0.0
                    let pluralSplitJoinBonus =
                        (form.singularizedSecondToken && form.replacementSuffix == "s" && !candidateIsCommonWord)
                        ? SplitJoinScoringConstants.pluralSplitJoinBonus
                        : 0.0
                    let anchoredStylizedBonus: Double
                    if isStylizedSingleTokenEntry(candidate), candidateToken.hasPrefix(window[0].normalized) {
                        anchoredStylizedBonus = SplitJoinScoringConstants.anchoredStylizedBonus
                    } else {
                        anchoredStylizedBonus = 0
                    }
                    let adjustedScore = ReplacementScore(
                        text: score.text,
                        phonetic: max(score.phonetic, fallbackPhoneticSimilarity),
                        context: score.context,
                        final: min(
                            1.0,
                            adjustedBaseFinal
                                + possessiveBonus(for: form.replacementSuffix)
                                + possessiveStylizedBonus
                                + pluralSplitJoinBonus
                                + anchoredStylizedBonus
                        )
                    )

                    if let currentBest = best {
                        if adjustedScore.final > currentBest.score.final {
                            secondBestScore = currentBest.score.final
                            best = Candidate(
                                entry: candidate,
                                score: adjustedScore,
                                replacementSuffix: form.replacementSuffix
                            )
                        } else if adjustedScore.final > secondBestScore {
                            secondBestScore = adjustedScore.final
                        }
                    } else {
                        best = Candidate(
                            entry: candidate,
                            score: adjustedScore,
                            replacementSuffix: form.replacementSuffix
                        )
                    }
                }
            }
        }

        guard let best else {
            stats.rejectedLowScore += 1
            return nil
        }

        if shouldRejectMismatchedSpelledUppercaseSequence(window: window, candidate: best.entry) {
            stats.rejectedLowScore += 1
            return nil
        }

        let hasCommonObservedShortToken =
            requiresContextualShortTokenEvidence
            && window.contains(where: {
                lexicon.isCommonWord(baseTokenForCommonWordGuard($0.normalized))
            })
            && !everydayWordsCarryEntrySounds(window: window, candidateToken: best.entry.tokens[0])

        let threshold = max(scorer.threshold(for: 2), splitJoinMinimumScore)
        var effectiveThreshold = threshold
        if isDelimitedSingleLetterTailLane {
            let observedJoined = window.map(\.normalized).joined()
            let candidateToken = best.entry.tokens[0]
            let textSimilarity = scorer.similarity(lhs: observedJoined, rhs: candidateToken)
            let observedPhonetic = encoder.scoringSignature(for: observedJoined, lexicon: lexicon)
            let candidatePhonetic = encoder.scoringSignature(for: candidateToken, lexicon: lexicon)
            let phoneticSimilarity = scorer.similarity(lhs: observedPhonetic, rhs: candidatePhonetic)

            let qualifiesSingleLetterTailLane =
                !lexicon.isCommonWord(candidateToken)
                && candidateToken.hasSuffix(window[1].normalized)
                && textSimilarity >= SplitJoinScoringConstants.singleLetterTailLaneTextSimilarityMinimum
                && phoneticSimilarity >= SplitJoinScoringConstants.singleLetterTailLanePhoneticSimilarityMinimum
                && hasSpokenLetterHeadPronunciationEvidence(
                    letter: window[0].normalized,
                    tail: window[1].normalized,
                    candidateToken: candidateToken
                )

            guard qualifiesSingleLetterTailLane else {
                stats.rejectedShortToken += 1
                return nil
            }
            effectiveThreshold = min(effectiveThreshold, SplitJoinScoringConstants.singleLetterTailLaneThreshold)
        }
        if best.replacementSuffix == "s",
           !lexicon.isCommonWord(best.entry.tokens[0]),
           best.score.phonetic >= SplitJoinScoringConstants.pluralSplitJoinPhoneticMinimum {
            // Guarded plural split-join lane for strong homophone evidence
            // (for example "sub queues" -> "subcues").
            effectiveThreshold = min(effectiveThreshold, SplitJoinScoringConstants.pluralSplitJoinThreshold)
        }
        if isStylizedSingleTokenEntry(best.entry) {
            let candidateToken = best.entry.tokens[0]
            let similarity = splitJoinStylizedSimilarity(window: window, candidateToken: candidateToken)
            let isAnchored = isAnchoredStylizedSplitJoin(window: window, candidateToken: candidateToken)
            let hasAnchoredTailEvidence = isAnchored
                && hasAnchoredStylizedTailGuardEvidence(window: window, candidateToken: candidateToken)
            // When the first word is the entry's own prefix, that shared prefix carries the
            // whole-form score, so the rest of the entry must also have been said: either
            // the tail resembles the entry's tail, or the spoken form carries all of its sounds.
            let hasEntryRemainderEvidence = !isAnchored
                || hasAnchoredTailEvidence
                || splitJoinFormsCoverEntrySounds(window: window, candidateToken: candidateToken)
            guard hasEntryRemainderEvidence else {
                stats.rejectedLowScore += 1
                return nil
            }

            // Keep split-join strict by default, but allow stylized single-token
            // brand-like entries when both text and phonetic evidence are strong.
            if similarity.text >= SplitJoinScoringConstants.stylizedStrongTextMinimum,
               similarity.blended >= SplitJoinScoringConstants.stylizedStrongBlendedMinimum {
                effectiveThreshold = min(effectiveThreshold, SplitJoinScoringConstants.stylizedStrongThreshold)
            } else if similarity.text >= SplitJoinScoringConstants.stylizedModerateTextMinimum,
                      similarity.blended >= SplitJoinScoringConstants.stylizedModerateBlendedMinimum {
                // Spoken split forms like "air act's" can still be a clean stylized
                // match when fallback phonetic shape is strong.
                effectiveThreshold = min(effectiveThreshold, SplitJoinScoringConstants.stylizedModerateThreshold)
            } else if hasAnchoredTailEvidence,
            similarity.text >= SplitJoinScoringConstants.stylizedAnchoredTextMinimum,
            similarity.phonetic >= SplitJoinScoringConstants.stylizedAnchoredPhoneticMinimum,
            similarity.blended >= SplitJoinScoringConstants.stylizedAnchoredBlendedMinimum {
                // Additional guarded lane for cases where Whisper splits a stylized
                // proper name into two spoken words while the remaining tail still
                // resembles the stylized ending.
                effectiveThreshold = min(effectiveThreshold, SplitJoinScoringConstants.stylizedAnchoredThreshold)
            }
        }

        guard best.score.final >= effectiveThreshold else {
            stats.rejectedLowScore += 1
            return nil
        }

        if secondBestScore > 0,
           (best.score.final - secondBestScore) < scorer.ambiguityMargin {
            stats.rejectedAmbiguity += 1
            return nil
        }

        if (hasCommonObservedShortToken || lexicon.isCommonWord(best.entry.tokens[0])),
           best.score.final < scorer.commonWordOverrideThreshold {
            stats.rejectedCommonWord += 1
            return nil
        }

        var replacementSuffix = best.replacementSuffix
        if replacementSuffix == "s",
           let candidateToken = best.entry.tokens.first,
           shouldInferSplitJoinPossessiveSuffix(
               observedCombined: window.map(\.normalized).joined(),
               observedTail: window[1].normalized,
               candidate: candidateToken,
               nextToken: end < tokens.count ? tokens[end] : nil,
               followingToken: end + 1 < tokens.count ? tokens[end + 1] : nil
           ) {
            replacementSuffix = "'s"
        }
        let normalizedReplacementSuffix = resolvedSplitJoinReplacementSuffix(
            basePhrase: best.entry.phrase,
            desiredSuffix: replacementSuffix
        )
        return proposedReplacement(
            entry: best.entry,
            suffix: normalizedReplacementSuffix,
            window: start..<end,
            tokens: tokens,
            text: text,
            score: best.score.final
        )
    }

    private func splitJoinStylizedFallbackPhoneticSimilarity(
        observedNormalized: String,
        observedPhonetic: String,
        observedFallback: String,
        candidate: CompiledEntry
    ) -> Double {
        guard let candidateFallback = candidate.stylizedFallbackPhonetic else { return 0 }
        let candidateToken = candidate.tokens[0]
        guard observedNormalized.count >= 4, candidateToken.count >= 5 else { return 0 }

        let fallbackSimilarity = scorer.similarity(lhs: observedFallback, rhs: candidateFallback)
        let runtimeSimilarity = scorer.similarity(lhs: observedPhonetic, rhs: candidate.phoneticPhrase)
        return max(fallbackSimilarity, runtimeSimilarity)
    }

    private func hasNumericShortTokenEvidence(
        window: [Token],
        forms: [JoinedObservedForm],
        candidates: [CompiledEntry]
    ) -> Bool {
        let originalJoined = window.map(\.normalized).joined()

        for form in forms where form.normalized != originalJoined {
            let observedPhonetic = encoder.scoringSignature(for: form.normalized, lexicon: lexicon)
            for candidate in candidates {
                let textSimilarity = candidate.matchingNormalizedPhrases
                    .map { scorer.similarity(lhs: form.normalized, rhs: $0) }
                    .max() ?? 0
                guard textSimilarity >= SplitJoinScoringConstants.numericShortTokenTextMinimum else {
                    continue
                }

                let phoneticSimilarity = scorer.similarity(
                    lhs: observedPhonetic,
                    rhs: candidate.phoneticPhrase
                )
                if phoneticSimilarity >= SplitJoinScoringConstants.numericShortTokenPhoneticMinimum {
                    return true
                }
            }
        }

        return false
    }

    private func splitJoinStylizedSimilarity(window: [Token], candidateToken: String) -> (text: Double, phonetic: Double, blended: Double) {
        let forms = splitJoinForms(from: window)
        guard !forms.isEmpty else { return (0, 0, 0) }

        var bestText = 0.0
        var bestPhonetic = 0.0
        var bestBlended = 0.0

        for form in forms {
            let textSimilarity = scorer.similarity(lhs: form.normalized, rhs: candidateToken)
            let observedPhonetic = encoder.scoringSignature(for: form.normalized, lexicon: lexicon)
            let candidatePhonetic = encoder.scoringSignature(for: candidateToken, lexicon: lexicon)
            let runtimePhoneticSimilarity = scorer.similarity(lhs: observedPhonetic, rhs: candidatePhonetic)
            let observedFallback = encoder.fallbackSignature(for: form.normalized)
            let candidateFallback = encoder.fallbackSignature(for: candidateToken)
            let fallbackPhoneticSimilarity = scorer.similarity(lhs: observedFallback, rhs: candidateFallback)
            let phoneticSimilarity = max(runtimePhoneticSimilarity, fallbackPhoneticSimilarity)
            let blended = (SplitJoinScoringConstants.blendedTextWeight * textSimilarity)
                + (SplitJoinScoringConstants.blendedPhoneticWeight * phoneticSimilarity)

            bestText = max(bestText, textSimilarity)
            bestPhonetic = max(bestPhonetic, phoneticSimilarity)
            bestBlended = max(bestBlended, blended)
        }

        return (bestText, bestPhonetic, bestBlended)
    }

    private func hasAnchoredStylizedTailGuardEvidence(window: [Token], candidateToken: String) -> Bool {
        guard window.count == 2 else { return false }

        let observedPrefix = window[0].normalized
        guard candidateToken.hasPrefix(observedPrefix) else { return false }

        let observedTail = window[1].normalized

        // Require the unmatched tail to resemble the brand tail so a shared prefix
        // cannot collapse a phonetically unrelated phrase into the dictionary entry.
        let candidateTail = String(candidateToken.dropFirst(observedPrefix.count))
        guard !candidateTail.isEmpty else { return false }

        let observedTailPhonetic = encoder.scoringSignature(for: observedTail, lexicon: lexicon)
        let candidateTailPhonetic = encoder.scoringSignature(for: candidateTail, lexicon: lexicon)
        let textSimilarity = scorer.similarity(lhs: observedTail, rhs: candidateTail)
        let phoneticSimilarity = scorer.similarity(lhs: observedTailPhonetic, rhs: candidateTailPhonetic)

        if textSimilarity >= SplitJoinScoringConstants.stylizedAnchoredTailGuardMinimumSimilarity {
            return true
        }

        guard observedTailPhonetic.count
                >= SplitJoinScoringConstants.stylizedAnchoredTailGuardMinimumPhoneticLength,
              candidateTailPhonetic.count
                >= SplitJoinScoringConstants.stylizedAnchoredTailGuardMinimumPhoneticLength else {
            return false
        }

        return phoneticSimilarity >= SplitJoinScoringConstants.stylizedAnchoredTailGuardMinimumSimilarity
    }

    private func shouldRejectFuzzyStylizedSplitJoinPluralForm(window: [Token], candidate: CompiledEntry) -> Bool {
        guard window.count == 2 else { return false }
        guard isStylizedSingleTokenEntry(candidate) else { return false }
        guard let candidateToken = candidate.tokens.first else { return false }
        let observedJoined = window.map(\.normalized).joined()
        guard !candidate.matchingNormalizedPhrases.contains(observedJoined) else { return false }
        let observedTail = window[1].normalized
        guard observedTail.hasSuffix("s"),
              !observedTail.hasSuffix("'s"),
              !observedTail.hasSuffix("s'") else {
            return false
        }

        let observedPrefix = window[0].normalized
        guard candidateToken.hasPrefix(observedPrefix) else { return true }

        let observedSingularTail = String(observedTail.dropLast())
        let candidateTail = String(candidateToken.dropFirst(observedPrefix.count))
        return observedSingularTail != candidateTail
    }
}
