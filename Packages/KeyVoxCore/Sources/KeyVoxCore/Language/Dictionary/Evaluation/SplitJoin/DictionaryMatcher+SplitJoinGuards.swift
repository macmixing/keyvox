import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

extension DictionaryMatcher {
    private static let domainLabelTokenRegex: NSRegularExpression? = try? NSRegularExpression(
        // Generic DNS label shape (no hardcoded TLD list).
        pattern: #"(?i)^[a-z0-9](?:[a-z0-9\-]{0,61}[a-z0-9])?$"#,
        options: []
    )

    func isAnchoredStylizedSplitJoin(window: [Token], candidateToken: String) -> Bool {
        guard window.count == 2 else { return false }
        let observedFirst = window[0].normalized
        guard observedFirst.count >= 3 else { return false }
        return candidateToken.hasPrefix(observedFirst)
    }

    // A joined form that does not start with every sound of the entry leaves part of the entry unsaid.
    func splitJoinFormsCoverEntrySounds(window: [Token], candidateToken: String) -> Bool {
        let candidateSounds = encoder.untruncatedScoringSignature(for: candidateToken, lexicon: lexicon)
        return splitJoinForms(from: window).contains { form in
            encoder.untruncatedScoringSignature(for: form.normalized, lexicon: lexicon).hasPrefix(candidateSounds)
        }
    }

    // A spoken letter stands in for the part of the entry before the spoken word only when
    // both are pronounced the same. Missing pronunciation data is intentionally permissive.
    func hasSpokenLetterHeadPronunciationEvidence(letter: String, tail: String, candidateToken: String) -> Bool {
        guard candidateToken.count > tail.count else { return true }
        let candidateHead = String(candidateToken.dropLast(tail.count))
        guard let letterPronunciation = lexicon.pronunciation(for: letter),
              let headPronunciation = lexicon.pronunciation(for: candidateHead) else {
            return true
        }
        return letterPronunciation == headPronunciation
    }

    // Everyday words stand in for a split entry only when their full pronunciations are known and
    // hold the same consonant sounds as the entry.
    func everydayWordsCarryEntrySounds(window: [Token], candidateToken: String) -> Bool {
        let pronunciations = window.compactMap { lexicon.pronunciation(for: $0.normalized) }
        guard pronunciations.count == window.count,
              pronunciations.allSatisfy({ $0.contains(PronunciationLexicon.phonemeSeparator) }) else {
            return false
        }
        return encoder.fallbackSignature(for: pronunciations.joined(separator: PronunciationLexicon.phonemeSeparator))
            == encoder.scoringSignature(for: candidateToken, lexicon: lexicon)
    }

    func shouldInferSplitJoinPossessiveSuffix(
        observedCombined: String,
        observedTail: String,
        candidate: String,
        nextToken: Token?,
        followingToken: Token?
    ) -> Bool {
        guard let nextToken else { return false }
        guard !candidate.hasSuffix("s") else { return false }
        let hasNounContext = nextToken.lexicalClass == .noun
        let hasAdjectiveNounContext =
            nextToken.lexicalClass == .adjective
            && followingToken?.lexicalClass == .noun
        guard hasNounContext || hasAdjectiveNounContext else { return false }
        let hasPossessiveSoundEnding =
            hasPossessiveLikeEnding(observedCombined)
            || hasPossessiveLikeEnding(observedTail)
        return hasPossessiveSoundEnding
    }

    private func hasPossessiveLikeEnding(_ token: String) -> Bool {
        token.hasSuffix("s")
            || token.hasSuffix("x")
            || token.hasSuffix("z")
            || token.hasSuffix("xe")
            || token.hasSuffix("ce")
            || token.hasSuffix("se")
            || token.hasSuffix("ze")
    }

    func isLikelyDomainTokenSplit(window: [Token], text: String) -> Bool {
        guard window.count >= 2 else { return false }
        guard let regex = Self.domainLabelTokenRegex else { return false }

        let nsText = text as NSString
        return window.dropFirst().contains { token in
            guard token.normalized.count >= 2 else { return false }
            let tokenRange = NSRange(location: 0, length: (token.normalized as NSString).length)
            guard regex.firstMatch(in: token.normalized, options: [], range: tokenRange) != nil else {
                return false
            }
            return token.range.location > 0
                && nsText.substring(with: NSRange(location: token.range.location - 1, length: 1)) == "."
        }
    }

    func isExplicitHyphenDelimitedSplit(window: [Token], text: String) -> Bool {
        guard window.count == 2 else { return false }
        let firstEnd = window[0].range.location + window[0].range.length
        let secondStart = window[1].range.location
        guard secondStart > firstEnd else { return false }

        let nsText = text as NSString
        let between = nsText.substring(with: NSRange(location: firstEnd, length: secondStart - firstEnd))
        let trimmed = between.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == "-" || trimmed == "‑" || trimmed == "–"
    }

    func isWhitespaceDelimitedSplit(window: [Token], text: String) -> Bool {
        guard window.count == 2 else { return false }
        let firstEnd = window[0].range.location + window[0].range.length
        let secondStart = window[1].range.location
        guard secondStart > firstEnd else { return false }

        let nsText = text as NSString
        let between = nsText.substring(with: NSRange(location: firstEnd, length: secondStart - firstEnd))
        return !between.isEmpty
            && between.unicodeScalars.allSatisfy { CharacterSet.whitespacesAndNewlines.contains($0) }
    }

    func isPunctuationBoundarySplit(window: [Token], text: String) -> Bool {
        guard window.count == 2 else { return false }
        let firstEnd = window[0].range.location + window[0].range.length
        let secondStart = window[1].range.location
        guard secondStart > firstEnd else { return false }

        // Sentence or clause punctuation followed by whitespace. Dotted forms
        // without whitespace ("A.I") are not boundaries.
        let nsText = text as NSString
        let between = nsText.substring(with: NSRange(location: firstEnd, length: secondStart - firstEnd))
        let boundaryPunctuation = CharacterSet(charactersIn: ".,;:!?…")
        return between.unicodeScalars.contains { boundaryPunctuation.contains($0) }
            && between.unicodeScalars.contains { CharacterSet.whitespacesAndNewlines.contains($0) }
    }

    func hasShortTokenSplitContext(start: Int, end: Int, tokens: [Token]) -> Bool {
        guard start > 0, end < tokens.count else { return false }
        let precedingClass = tokens[start - 1].lexicalClass
        return (precedingClass == .noun || precedingClass == .particle)
            && tokens[end].lexicalClass == .adverb
    }
}
