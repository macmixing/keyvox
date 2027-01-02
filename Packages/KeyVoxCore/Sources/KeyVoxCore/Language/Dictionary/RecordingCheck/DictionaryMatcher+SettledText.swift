import Foundation

extension DictionaryMatcher {
    /// What is left to change in a text whose parts were checked with their recording, or nil when it has
    /// to be gone through again.
    func settledReplacements(in text: String, findings: DictionaryCheckFindings) -> Selection? {
        guard let (selection, openSeams) = findings.selection(for: text) else { return nil }
        let needsAnotherLook = openSeams.contains { !isSettled(selection, at: $0, refusals: findings.refusals) }
        return needsAnotherLook ? nil : selection
    }

    /// Whether the words around a seam change the same way when they are read together, so that no entry
    /// runs across it and no name does.
    private func isSettled(_ selection: Selection, at seam: Int, refusals: DictionaryRefusals) -> Bool {
        let reach = max(SoundMatchPolicy.maximumWords, longEntryIndex.maximumTokenCount)
        let text = selection.text as NSString
        let decided = Self.range(of: reach, around: seam, in: text)
        // The words that only tell the language and the meaning of the others.
        let read = Self.range(of: reach * 3, around: seam, in: text)
        let words = text.substring(with: read)
        let together = selectReplacements(in: words, refusals: refusals)
        guard together.text == words, together.sounds != nil else { return false }

        func changes(_ selection: Selection, offset: Int) -> Set<Change> {
            Set(selection.replacements.compactMap {
                let range = NSRange(location: $0.range.location + offset, length: $0.range.length)
                guard NSIntersectionRange(range, decided).length > 0 else { return nil }
                return Change(range: range, replacement: $0.replacement)
            })
        }
        return changes(together, offset: read.location) == changes(selection, offset: 0)
    }

    private struct Change: Hashable {
        let range: NSRange
        let replacement: String
    }

    /// The range of up to `count` words on each side of a place between two words.
    private static func range(of count: Int, around seam: Int, in text: NSString) -> NSRange {
        func isSpace(_ index: Int) -> Bool {
            Unicode.Scalar(text.character(at: index))?.properties.isWhitespace == true
        }
        var start = seam
        var end = seam
        for _ in 0..<count {
            while start > 0, isSpace(start - 1) { start -= 1 }
            while start > 0, !isSpace(start - 1) { start -= 1 }
            while end < text.length, isSpace(end) { end += 1 }
            while end < text.length, !isSpace(end) { end += 1 }
        }
        return NSRange(location: start, length: end - start)
    }
}
