import Foundation
import KeyVoxPronunciation

extension DictionaryMatcher {
    /// The words of a text, and the entries that some of them sound like.
    private struct Resemblance {
        let words: [SoundMatchWord]
        let entries: [(positions: Range<Int>, closest: SoundWindow.Closest)]
    }

    /// What a recording can decide about a text: the matcher's own changes of words, and entries
    /// that sound like other words without being close enough for the matcher. Comes with all the
    /// matcher would change, so that it need not go through the text again.
    func recordingCandidates(in text: String) -> (candidates: [RecordingCheckCandidate], selection: Selection) {
        let selection = selectReplacements(in: text, refusals: .none)
        // With an email address written out it is another text than the engine's.
        guard selection.text == text, let soundIndex, let resemblance = resemblance(of: text, to: soundIndex) else {
            return ([], selection)
        }
        let tokens = selection.tokens
        let words = resemblance.words
        let respelled = selection.replacements.filter { isRespelling($0, of: tokens) }
        let changes = selection.replacements.filter { !isRespelling($0, of: tokens) }
        let isFree = freeWords(tokens: tokens, words: words, selected: respelled, soundIndex: soundIndex)
        let others = resemblance.entries.compactMap { positions, closest -> ProposedReplacement? in
            guard positions.allSatisfy({ isFree[$0] }) else { return nil }
            let other = proposal(closest.replacement, at: positions, of: tokens, score: closest.sound.similarity)
            let isChange = changes.contains { $0.range == other.range && $0.replacement == other.replacement }
            return isChange || crossesSentenceEnd(other, tokens: tokens, text: text) ? nil : other
        }

        func candidate(_ origin: RecordingCheckCandidate.Origin, _ replacement: ProposedReplacement) -> RecordingCheckCandidate {
            let heard = words[replacement.tokenStart..<replacement.tokenEndExclusive]
            return RecordingCheckCandidate(
                origin: origin,
                range: replacement.range,
                replacement: replacement.replacement,
                isKnown: heard.allSatisfy(\.isKnown),
                spellingSimilarity: scorer.similarity(
                    lhs: heard.map(\.normalized).joined(),
                    rhs: DictionaryTextNormalization.normalizedPhrase(replacement.replacement).filter { $0 != " " }
                )
            )
        }
        return (changes.map { candidate(.matcher, $0) } + mostSimilar(others).map { candidate(.recording, $0) }, selection)
    }

    private func resemblance(of text: String, to soundIndex: DictionarySoundIndex) -> Resemblance? {
        let tokens = words(of: text)
        guard let scope = soundMatchScope(of: tokens) else { return nil }
        var reader = SoundMatchWordReader(text: text, lexicon: lexicon, pronouncer: pronouncer)
        let words = reader.words(from: tokens)
        let isFree = freeWords(tokens: tokens, words: words, selected: [], soundIndex: soundIndex)
        return Resemblance(words: words, entries: windows(of: words, isFree: isFree, scope: scope).compactMap { positions, window in
            window.recordingCandidate(in: soundIndex).map { (positions, $0) }
        })
    }

    /// Where the words in `ranges` of a text are, for the matcher to find them again in it.
    func refusals(of ranges: [NSRange], in text: String) -> DictionaryRefusals {
        guard !ranges.isEmpty else { return .none }
        let tokens = tokenize(text)
        let words = tokens.map(\.normalized)
        var refusals = DictionaryRefusals.none
        for range in ranges {
            let positions = tokens.indices.filter { NSIntersectionRange(tokens[$0].range, range).length > 0 }
            guard let first = positions.first, let last = positions.last else { continue }
            refusals.add(first..<(last + 1), of: words)
        }
        return refusals
    }

    /// Changes of refused words only remain when they keep the words.
    func removingRefused(
        _ refusedPositions: Set<Int>,
        from proposed: [ProposedReplacement],
        tokens: [Token]
    ) -> [ProposedReplacement] {
        guard !refusedPositions.isEmpty else { return proposed }
        return proposed.filter { replacement in
            (replacement.tokenStart..<replacement.tokenEndExclusive).allSatisfy { !refusedPositions.contains($0) }
                || isRespelling(replacement, of: tokens)
        }
    }

    /// Whether a change keeps the letters and digits, and only sets capitals, spaces or signs.
    func isRespelling(_ replacement: ProposedReplacement, of tokens: [Token]) -> Bool {
        tokens[replacement.tokenStart..<replacement.tokenEndExclusive].map(\.normalized).joined()
            == DictionaryTextNormalization.normalizedPhrase(replacement.replacement).filter { $0 != " " }
    }

    private func mostSimilar(_ proposed: [ProposedReplacement]) -> [ProposedReplacement] {
        var kept: [ProposedReplacement] = []
        let ordered = proposed.enumerated().sorted {
            ($1.element.score, $0.offset) < ($0.element.score, $1.offset)
        }
        for (_, replacement) in ordered where kept.count < RecordingCheckPolicy.maximumCandidates {
            let overlapping = kept.count { NSIntersectionRange($0.range, replacement.range).length > 0 }
            if overlapping < RecordingCheckPolicy.maximumCandidatesPerPlace { kept.append(replacement) }
        }
        return kept
    }
}
