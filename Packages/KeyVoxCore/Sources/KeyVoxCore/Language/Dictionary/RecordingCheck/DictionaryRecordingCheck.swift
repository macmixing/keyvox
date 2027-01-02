import Foundation

/// Lets the recording of a dictation decide where dictionary entries belong, for as long as the
/// speech engine holds it.
struct DictionaryRecordingCheck: Sendable {
    struct Outcome: Sendable {
        /// The text with the entries the matcher would have missed.
        let text: String
        /// What the matcher has to know when it goes through the text later.
        let findings: DictionaryCheckFindings
    }

    private let postProcessor: TranscriptionPostProcessor
    private let dictionaryEntries: [DictionaryEntry]

    /// Nil without entries to check.
    init?(postProcessor: TranscriptionPostProcessor, dictionaryEntries: [DictionaryEntry]) {
        guard !dictionaryEntries.isEmpty else { return nil }
        self.postProcessor = postProcessor
        self.dictionaryEntries = dictionaryEntries
    }

    /// Changes nothing when the engine cannot compare wordings any more.
    func check(_ text: String, against speech: (any RecordedSpeech)?, languageCode: String?) async -> Outcome {
        guard !text.isEmpty else { return Outcome(text: text, findings: .none) }
        guard let speech else {
            let words = await postProcessor.withDictionaryMatcher(
                entries: dictionaryEntries,
                languageCode: languageCode
            ) { $0.words(of: text).map(\.normalized) }
            return Outcome(text: text, findings: DictionaryCheckFindings(uncheckedWords: words))
        }
        let (candidates, selection) = await postProcessor.withDictionaryMatcher(
            entries: dictionaryEntries,
            languageCode: languageCode
        ) { $0.recordingCandidates(in: text) }
        let unchanged = Outcome(
            text: text,
            findings: DictionaryCheckFindings(
                settled: DictionarySettledText(text: text, selection: selection),
                refusals: DictionaryRefusals(words: selection.tokens.map(\.normalized), refused: [])
            )
        )
        guard !candidates.isEmpty,
              let alignment = RecordedTextAlignment(text: text, recordedText: speech.text) else { return unchanged }

        let fits = await fits(of: candidates, in: text, alignment: alignment, speech: speech)
        let decision = RecordingCheckDecision(candidates: candidates, fits: fits, engine: speech.engine)
        guard !decision.added.isEmpty || !decision.refused.isEmpty else { return unchanged }
        return await postProcessor.withDictionaryMatcher(
            entries: dictionaryEntries,
            languageCode: languageCode
        ) { matcher in
            let (checkedText, refused) = decision.applied(to: text)
            let tokens = matcher.words(of: checkedText)
            let words = tokens.map(\.normalized)
            return Outcome(
                text: checkedText,
                findings: DictionaryCheckFindings(
                    settled: DictionarySettledText(text: checkedText, selection: selection, decision: decision),
                    refusals: DictionaryRefusals(words: words, refused: refused.compactMap { range in
                        let positions = tokens.indices.filter { NSIntersectionRange(tokens[$0].range, range).length > 0 }
                        guard let first = positions.first, let last = positions.last else { return nil }
                        return first..<(last + 1)
                    })
                )
            )
        }
    }

    private func fits(
        of candidates: [RecordingCheckCandidate],
        in text: String,
        alignment: RecordedTextAlignment,
        speech: any RecordedSpeech
    ) async -> [RecordedWordingFit?] {
        var fits = [RecordedWordingFit?](repeating: nil, count: candidates.count)
        var wordings: [RecordedWording] = []
        var positions: [Int] = []
        for (position, candidate) in candidates.enumerated() {
            guard let range = alignment.recordedRange(of: candidate.range) else { continue }
            positions.append(position)
            wordings.append(RecordedWording(
                range: range,
                text: candidate.spoken(inPlaceOf: (text as NSString).substring(with: candidate.range)),
                minimumLead: RecordingCheckPolicy.minimumLead(for: candidate.origin, engine: speech.engine),
                advantage: { candidate.advantage(tokenCount: $0, engine: speech.engine) },
                minimumDifference: { candidate.minimumDifference(tokenCount: $0, engine: speech.engine) }
            ))
        }
        let compared = await speech.fits(
            of: wordings,
            maximumStepCount: RecordingCheckPolicy.maximumStepCount(
                transcriptionStepCount: speech.stepCount,
                engine: speech.engine
            )
        )
        for (position, fit) in zip(positions, compared) { fits[position] = fit }
        return fits
    }
}
