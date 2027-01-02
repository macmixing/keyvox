import Foundation
import KeyVoxPronunciation

extension DictionaryMatcher {
    /// What a recording can decide about a text: the matcher's own changes of words, and entries
    /// that sound like other words without being close enough for the matcher. Comes with all the
    /// matcher would change, so that it need not go through the text again.
    func recordingCandidates(in text: String) -> (candidates: [RecordingCheckCandidate], selection: Selection) {
        let selection = selectReplacements(in: text, refusals: .none)
        // With an email address written out it is another text than the engine's.
        guard selection.text == text else { return ([], selection) }
        // The text may be a part of a longer one that the matcher changes more in.
        let part = selection.sounds?.scope == .anyWords
            ? selection
            : selectReplacements(in: text, refusals: .none, isPart: true)
        return (recordingCandidates(for: part, in: text), selection)
    }

    /// An entry the matcher left out.
    private typealias Other = (replacement: ProposedReplacement, isAnotherLongWord: Bool)

    private func recordingCandidates(for selection: Selection, in text: String) -> [RecordingCheckCandidate] {
        guard let soundIndex, let sounds = selection.sounds else { return [] }
        let tokens = selection.tokens
        let words = sounds.words
        let settled = selection.replacements.filter { isRespelling($0, of: tokens) || soundsTheSame($0, as: words) }
        let changes = selection.replacements.filter { change in !settled.contains { $0.range == change.range } }
        let isFree = freeWords(tokens: tokens, words: words, selected: settled, soundIndex: soundIndex)
        let others = similarEntries(to: sounds, tokens: tokens, soundIndex: soundIndex).compactMap { positions, candidate -> Other? in
            guard positions.allSatisfy({ isFree[$0] }),
                  let other = proposal(candidate.match, at: positions, of: sounds, tokens: tokens, text: text),
                  !soundsTheSame(other, as: words) else { return nil }
            return changes.contains { $0.range == other.range && $0.replacement == other.replacement }
                ? nil
                : (other, candidate.isAnotherLongWord)
        }

        func candidate(
            _ origin: RecordingCheckCandidate.Origin,
            _ replacement: ProposedReplacement,
            isAnotherLongWord: Bool = false
        ) -> RecordingCheckCandidate {
            let heard = words[replacement.tokenStart..<replacement.tokenEndExclusive]
            return RecordingCheckCandidate(
                origin: origin,
                range: replacement.range,
                replacement: replacement.replacement,
                isKnown: heard.allSatisfy(\.isListed),
                isOneWord: heard.count == 1,
                isCapitalized: tokens[replacement.tokenStart].raw.first?.isUppercase == true,
                isOwnName: heard.allSatisfy(\.isOwnName),
                isAnotherLongWord: isAnotherLongWord,
                spellingSimilarity: scorer.similarity(
                    lhs: heard.map(\.normalized).joined(),
                    rhs: DictionaryTextNormalization.normalizedPhrase(replacement.replacement).filter { $0 != " " }
                )
            )
        }
        return changes.map { candidate(.matcher, $0) }
            + mostSimilar(others).map { candidate(.recording, $0.replacement, isAnotherLongWord: $0.isAnotherLongWord) }
    }

    /// The entries that some of the words sound like.
    private func similarEntries(
        to sounds: SoundMatchText,
        tokens: [Token],
        soundIndex: DictionarySoundIndex
    ) -> [(positions: Range<Int>, candidate: SoundWindow.RecordingCandidate)] {
        let isFree = freeWords(tokens: tokens, words: sounds.words, selected: [], soundIndex: soundIndex)
        let candidates = windows(of: sounds, isFree: isFree).compactMap { positions, window, _ in
            window.recordingCandidate(in: soundIndex).map { (positions: positions, candidate: $0) }
        }
        return candidates.compactMap { positions, candidate in
            // Words around others that are as close without them were said by themselves, and those around
            // another word do not make it the entry.
            let isCloserWithFewerWords = candidates.contains {
                ($0.candidate.isAnotherWord || $0.positions.count < positions.count)
                    && $0.positions.clamped(to: positions) == $0.positions
                    && $0.candidate.match.entry.phrase == candidate.match.entry.phrase
                    && $0.candidate.match.score >= candidate.match.score
            }
            return isCloserWithFewerWords || candidate.isLongWordWithOtherSyllables ? nil : (positions, candidate)
        }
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

    /// Whether the entry is said like the words heard. No recording can tell the two apart, so the matcher
    /// decides alone.
    private func soundsTheSame(_ replacement: ProposedReplacement, as words: [SoundMatchWord]) -> Bool {
        let heard = words[replacement.tokenStart..<replacement.tokenEndExclusive].flatMap(\.phonemes)
        return !heard.isEmpty && pronouncer.readings(ofPhrase: replacement.replacement).contains(heard)
    }

    private func mostSimilar(_ proposed: [Other]) -> [Other] {
        var kept: [Other] = []
        let ordered = proposed.enumerated().sorted {
            ($1.element.replacement.score, $0.offset) < ($0.element.replacement.score, $1.offset)
        }
        for (_, other) in ordered where kept.count < RecordingCheckPolicy.maximumCandidates {
            // Words without their last one may be the same change as those words themselves.
            let replacement = other.replacement
            guard !kept.contains(where: {
                $0.replacement.range == replacement.range && $0.replacement.replacement == replacement.replacement
            }) else { continue }
            let overlapping = kept.count { NSIntersectionRange($0.replacement.range, replacement.range).length > 0 }
            if overlapping < RecordingCheckPolicy.maximumCandidatesPerPlace { kept.append(other) }
        }
        return kept
    }
}
