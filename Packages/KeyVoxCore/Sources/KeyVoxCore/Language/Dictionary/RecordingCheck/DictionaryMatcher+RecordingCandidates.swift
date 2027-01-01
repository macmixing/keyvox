import Foundation
import KeyVoxPronunciation

extension DictionaryMatcher {
    /// What a recording can decide about a text: the matcher's own changes of words, and entries
    /// that sound like other words without being close enough for the matcher.
    func recordingCandidates(in text: String) -> [RecordingCheckCandidate] {
        guard let soundIndex else { return [] }
        let selection = selectReplacements(in: text, refusals: .none)
        let tokens = selection.tokens
        guard let scope = soundMatchScope(of: tokens) else { return [] }
        var reader = SoundMatchWordReader(text: selection.text, lexicon: lexicon, pronouncer: pronouncer)
        let words = reader.words(from: tokens)
        let respelled = selection.replacements.filter { isRespelling($0, of: tokens) }
        let changes = selection.replacements.filter { !isRespelling($0, of: tokens) }

        let isFree = freeWords(tokens: tokens, words: words, selected: respelled, soundIndex: soundIndex)
        let others = windows(of: words, isFree: isFree, scope: scope).compactMap { positions, window -> ProposedReplacement? in
            guard let closest = window.recordingCandidate(in: soundIndex) else { return nil }
            let other = proposal(closest.replacement, at: positions, of: tokens, score: closest.sound.similarity)
            let isChange = changes.contains { $0.range == other.range && $0.replacement == other.replacement }
            return isChange || crossesSentenceEnd(other, tokens: tokens, text: selection.text) ? nil : other
        }

        func candidate(_ origin: RecordingCheckCandidate.Origin, _ replacement: ProposedReplacement) -> RecordingCheckCandidate {
            RecordingCheckCandidate(
                origin: origin,
                range: replacement.range,
                replacement: replacement.replacement,
                isKnown: words[replacement.tokenStart..<replacement.tokenEndExclusive].allSatisfy(\.isKnown)
            )
        }
        let candidates = changes.map { candidate(.matcher, $0) } + mostSimilar(others).map { candidate(.recording, $0) }
        guard selection.text != text else { return candidates }
        let unchangedEnds = UnchangedTextEnds(of: text, in: selection.text)
        return candidates.compactMap { candidate in
            unchangedEnds.originalRange(of: candidate.range).map(candidate.moved(to:))
        }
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
