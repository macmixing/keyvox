import Foundation
import KeyVoxPronunciation

extension DictionaryMatcher {
    /// What a recording can decide about a text: the matcher's own changes of words, and entries
    /// that sound like other words without being close enough for the matcher. Comes with all the
    /// matcher would change, so that it need not go through the text again.
    func recordingCandidates(in text: String) -> (candidates: [RecordingCheckCandidate], selection: Selection) {
        let selection = selectReplacements(in: text, refusals: .none)
        // With an email address written out it is another text than the engine's.
        guard selection.text == text, let soundIndex, let sounds = selection.sounds else {
            return ([], selection)
        }
        let tokens = selection.tokens
        let words = sounds.words
        let respelled = selection.replacements.filter { isRespelling($0, of: tokens) }
        let changes = selection.replacements.filter { !isRespelling($0, of: tokens) }
        let isFree = freeWords(tokens: tokens, words: words, selected: respelled, soundIndex: soundIndex)
        let others = similarEntries(to: sounds, tokens: tokens, soundIndex: soundIndex).compactMap { positions, match -> ProposedReplacement? in
            guard positions.allSatisfy({ isFree[$0] }),
                  let other = proposal(match, at: positions, of: sounds, tokens: tokens, text: text) else { return nil }
            return changes.contains { $0.range == other.range && $0.replacement == other.replacement } ? nil : other
        }

        func candidate(_ origin: RecordingCheckCandidate.Origin, _ replacement: ProposedReplacement) -> RecordingCheckCandidate {
            let heard = words[replacement.tokenStart..<replacement.tokenEndExclusive]
            return RecordingCheckCandidate(
                origin: origin,
                range: replacement.range,
                replacement: replacement.replacement,
                isKnown: heard.allSatisfy { $0.isKnown || $0.standing == .listed && !$0.isWrittenAsName },
                isOneWord: heard.count == 1,
                hasOtherConsonants: origin == .matcher && hasOtherConsonants(replacement, than: heard),
                spellingSimilarity: scorer.similarity(
                    lhs: heard.map(\.normalized).joined(),
                    rhs: DictionaryTextNormalization.normalizedPhrase(replacement.replacement).filter { $0 != " " }
                )
            )
        }
        return (changes.map { candidate(.matcher, $0) } + mostSimilar(others).map { candidate(.recording, $0) }, selection)
    }

    /// Whether an entry is mostly another word, by the consonants of its closest reading.
    private func hasOtherConsonants(
        _ replacement: ProposedReplacement,
        than heard: ArraySlice<SoundMatchWord>
    ) -> Bool {
        guard replacement.score < RecordingCheckPolicy.closeSimilarity else { return false }
        let consonants = SpokenConsonants(heard.flatMap(\.phonemes))
        let differingShare = pronouncer.readings(ofPhrase: replacement.replacement)
            .map { SpokenConsonants($0).differingShare(from: consonants) }.min() ?? 0
        return differingShare >= RecordingCheckPolicy.minimumShareOfOtherConsonants
    }

    /// The entries that some of the words sound like.
    private func similarEntries(
        to sounds: SoundMatchText,
        tokens: [Token],
        soundIndex: DictionarySoundIndex
    ) -> [(positions: Range<Int>, match: SoundWindow.Match)] {
        let isFree = freeWords(tokens: tokens, words: sounds.words, selected: [], soundIndex: soundIndex)
        let candidates = windows(of: sounds, isFree: isFree).compactMap { positions, window, _ in
            window.recordingCandidate(in: soundIndex).map { (positions: positions, candidate: $0) }
        }
        // The words around another word do not make it the entry.
        let others = candidates.filter(\.candidate.isAnotherWord)
        return candidates.compactMap { positions, candidate in
            let isAnotherWord = others.contains {
                positions.contains($0.positions.lowerBound)
                    && $0.candidate.match.entry.phrase == candidate.match.entry.phrase
                    && $0.candidate.match.score >= candidate.match.score
            }
            return isAnotherWord ? nil : (positions, candidate.match)
        }
    }

    /// Where the words in `ranges` of a text are, for the matcher to find them again in it.
    func refusals(of ranges: [NSRange], in text: String) -> DictionaryRefusals {
        guard !ranges.isEmpty else { return .none }
        let tokens = words(of: text)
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
            // Words without their last one may be the same change as those words themselves.
            guard !kept.contains(where: { $0.range == replacement.range && $0.replacement == replacement.replacement }) else { continue }
            let overlapping = kept.count { NSIntersectionRange($0.range, replacement.range).length > 0 }
            if overlapping < RecordingCheckPolicy.maximumCandidatesPerPlace { kept.append(replacement) }
        }
        return kept
    }
}
