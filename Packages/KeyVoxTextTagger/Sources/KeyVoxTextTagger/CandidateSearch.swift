import Foundation

/// Find one batch of starting positions in parallel with contextual encoding.
/// Matches can cross the batch limit because every lookup sees the entire text.
final class CandidateSearch: @unchecked Sendable {
    private let queue = DispatchQueue(label: "KeyVoxTextTagger.lookup", qos: .userInitiated)
    private var buffered = [(Range<Int>, String, [String])]()

    init(resolver: SoundAlikeCandidateResolver, input: WordSpanTokenizer, starts: Range<Int>) {
        queue.async { [self] in
            resolver.matches(input, starts: starts) { buffered.append(($0, $1, $2)) }
        }
    }

    func visit(_ body: (Range<Int>, String, [String]) -> Void) {
        // The serial queue publishes completed rows before the caller reads them.
        let rows = queue.sync { buffered }
        for (range, key, choices) in rows { body(range, key, choices) }
    }
}
