import Foundation

/// A text whose dictionary changes are settled, so that the matcher need not go through it again.
struct DictionarySettledText: Sendable {
    let text: String
    let selection: DictionaryMatcher.Selection

    /// `text` is what `selection` was made for.
    init(text: String, selection: DictionaryMatcher.Selection) {
        self.text = text
        // Only the changes are needed from here on.
        self.selection = DictionaryMatcher.Selection(
            text: selection.text,
            replacements: selection.replacements,
            stats: selection.stats
        )
    }

    /// The text after a decision about it, which leaves the changes of all other words.
    init(text: String, selection: DictionaryMatcher.Selection, decision: RecordingCheckDecision) {
        let decided = (decision.added + decision.refused).map(\.range)
        let replacements = selection.replacements.compactMap { change -> DictionaryMatcher.ProposedReplacement? in
            guard !decided.contains(where: { NSIntersectionRange($0, change.range).length > 0 }) else { return nil }
            return change.moved(by: decision.added.reduce(0) { shift, added in
                guard added.range.location < change.range.location else { return shift }
                return shift + added.replacement.utf16.count - added.range.length
            })
        }
        self.init(
            text: text,
            selection: DictionaryMatcher.Selection(text: text, replacements: replacements, stats: selection.stats)
        )
    }
}

private extension DictionaryMatcher.ProposedReplacement {
    func moved(by offset: Int) -> Self {
        Self(
            tokenStart: tokenStart,
            tokenEndExclusive: tokenEndExclusive,
            range: NSRange(location: range.location + offset, length: range.length),
            replacement: replacement,
            score: score,
            requiresPeerSupport: requiresPeerSupport,
            difference: difference
        )
    }
}
