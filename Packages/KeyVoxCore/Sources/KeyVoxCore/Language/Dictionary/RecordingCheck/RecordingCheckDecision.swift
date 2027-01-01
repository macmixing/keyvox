import Foundation

/// Which candidates the recording supports.
struct RecordingCheckDecision: Sendable {
    /// Entries to write, in the order of the text.
    private(set) var added: [RecordingCheckCandidate] = []
    /// Changes of the matcher that must not be made, in the order of the text.
    private(set) var refused: [RecordingCheckCandidate] = []

    init(
        candidates: [RecordingCheckCandidate],
        fits: [RecordedWordingFit?],
        engine: RecordingCheckPolicy.Engine
    ) {
        let weights = RecordingCheckPolicy.weights(for: engine)
        var supported: [(candidate: RecordingCheckCandidate, evidence: Double)] = []
        for (candidate, fit) in zip(candidates, fits) {
            // Without a comparison the matcher decides alone.
            guard let fit else { continue }
            if let difference = fit.difference {
                // The comparison already stopped at the least evidence.
                let evidence = candidate.evidence(difference: difference, tokenCount: fit.tokenCount, weights: weights)
                supported.append((candidate, evidence))
            } else if candidate.origin == .matcher, candidate.isKnown {
                // Words nobody knows are a misspelling either way, so the matcher's entry stays.
                refused.append(candidate)
            }
        }
        var chosen: [RecordingCheckCandidate] = []
        for (candidate, _) in supported.sorted(by: { $0.evidence > $1.evidence })
        where !chosen.contains(where: { $0.overlaps(candidate) }) {
            chosen.append(candidate)
        }
        added = chosen.filter { $0.origin == .recording }.sorted { $0.range.location < $1.range.location }
        refused = refused.filter { change in !added.contains { $0.overlaps(change) } }
            .sorted { $0.range.location < $1.range.location }
    }

    /// The text with the added entries, and where the refused changes are in it.
    func applied(to text: String) -> (text: String, refused: [NSRange]) {
        let output = NSMutableString(string: text)
        var shift = 0
        var refusedRanges: [NSRange] = []
        for candidate in (added + refused).sorted(by: { $0.range.location < $1.range.location }) {
            let range = NSRange(location: candidate.range.location + shift, length: candidate.range.length)
            guard candidate.origin == .recording else {
                refusedRanges.append(range)
                continue
            }
            output.replaceCharacters(in: range, with: candidate.replacement)
            shift += candidate.replacement.utf16.count - range.length
        }
        return (output as String, refusedRanges)
    }
}
