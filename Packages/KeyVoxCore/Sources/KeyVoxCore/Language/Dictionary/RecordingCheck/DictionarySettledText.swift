import Foundation

/// A text whose dictionary changes are settled, so that the matcher need not go through it again.
struct DictionarySettledText: Sendable {
    private static let sentenceEnds: Set<Character> = [".", "!", "?", "…"]

    private let text: [UTF16.CodeUnit]
    private let endsSentence: Bool
    private let selection: DictionaryMatcher.Selection

    /// `text` is what `selection` was made for.
    init(text: String, selection: DictionaryMatcher.Selection) {
        self.text = Array(text.utf16)
        endsSentence = text.last.map(Self.sentenceEnds.contains) ?? true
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

    /// The changes of a text made of settled ones, or nil when it holds anything else. Comes with where a
    /// part begins in the middle of a sentence, since words on both sides of that may be one entry.
    static func selection(
        for text: String,
        madeOf parts: [DictionarySettledText]
    ) -> (selection: DictionaryMatcher.Selection, openSeams: [Int])? {
        let units = Array(text.utf16)
        // With an email address written out, the changes are for another text than the part's.
        if let only = parts.first, parts.count == 1 { return only.text == units ? (only.selection, []) : nil }
        var joined = DictionaryMatcher.Selection(text: text)
        var openSeams: [Int] = []
        var end = 0
        var endsSentence = true
        for part in parts {
            let start = units[end...].firstIndex { !isSpace($0) } ?? units.count
            guard part.selection.text.utf16.elementsEqual(part.text),
                  units[start...].starts(with: part.text) else { return nil }
            if !endsSentence, !units[end..<start].contains(where: isLineBreak) { openSeams.append(start) }
            joined.replacements += part.selection.replacements.map { $0.moved(by: start) }
            joined.stats.add(part.selection.stats)
            end = start + part.text.count
            endsSentence = part.endsSentence
        }
        return units[end...].allSatisfy(isSpace) && !parts.isEmpty ? (joined, openSeams) : nil
    }

    private static func isSpace(_ unit: UTF16.CodeUnit) -> Bool {
        Unicode.Scalar(unit)?.properties.isWhitespace == true
    }

    private static func isLineBreak(_ unit: UTF16.CodeUnit) -> Bool {
        Unicode.Scalar(unit).map(CharacterSet.newlines.contains) == true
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
