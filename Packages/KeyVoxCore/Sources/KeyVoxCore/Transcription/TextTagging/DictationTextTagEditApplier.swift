import Foundation

public enum DictationTextTagEditApplier {
    public static func apply(
        _ edits: [DictationTextTagEdit],
        to input: DictationTextTaggerInput,
        includesApostrophe: (String) -> Bool = { _ in false }
    ) -> String {
        apply(edits, inputs: [input], includesApostrophe: includesApostrophe)[0]
    }

    /// Accept an edit only when it maps safely in both original texts.
    public static func apply(
        _ edits: [DictationTextTagEdit],
        inline: DictationTextTaggerInput,
        paragraphs: DictationTextTaggerInput,
        includesApostrophe: (String) -> Bool = { _ in false }
    ) -> (inlineText: String, paragraphsText: String) {
        let results = apply(edits, inputs: [inline, paragraphs], includesApostrophe: includesApostrophe)
        return (results[0], results[1])
    }

    private struct Change {
        let ranges: [NSRange]
        let replacement: String
        let isSpan: Bool
    }

    private static func apply(
        _ edits: [DictationTextTagEdit],
        inputs: [DictationTextTaggerInput],
        includesApostrophe: (String) -> Bool
    ) -> [String] {
        guard !edits.isEmpty else { return inputs.map(\.text) }
        let sources = inputs.map { Source($0, includesApostrophe: includesApostrophe) }
        let original = sources[0]
        guard sources.dropFirst().allSatisfy({ original.hasSameWords(as: $0) }) else {
            return inputs.map(\.text)
        }

        var changes: [Change] = []
        for edit in edits {
            let ranges = sources.compactMap { $0.target(for: edit) }
            guard ranges.count == sources.count else { continue }
            switch edit {
            case .replaceBoundary(_, let replacement):
                changes.append(Change(ranges: ranges, replacement: replacement == .comma ? ", " : " ", isSpan: false))
            case .setCasing(_, let casing):
                let word = original.text.substring(with: ranges[0])
                changes.append(Change(ranges: ranges, replacement: cased(word, as: casing), isSpan: false))
            case .replaceSpan(_, let replacement):
                let words = DictationWordSpan.tokenize(replacement, includesApostrophe: includesApostrophe)
                let text = replacement as NSString
                guard span(words[...], in: text) == NSRange(location: 0, length: text.length) else { continue }
                changes.append(Change(ranges: ranges, replacement: replacement, isSpan: true))
            }
        }

        // Phrase replacements supply their own casing, even for one-word spans.
        changes.sort {
            let lhs = $0.ranges[0].location
            let rhs = $1.ranges[0].location
            return lhs == rhs ? $0.isSpan && !$1.isSpan : lhs < rhs
        }
        var end = 0
        let accepted = changes.filter { change in
            guard change.ranges[0].location >= end else { return false }
            end = NSMaxRange(change.ranges[0])
            return true
        }
        return inputs.enumerated().map { index, input in
            let result = NSMutableString(string: input.text)
            for change in accepted.reversed() {
                result.replaceCharacters(in: change.ranges[index], with: change.replacement)
            }
            return result as String
        }
    }

    private struct Source {
        let text: NSString
        let words: [DictationWordSpan]
        let locks: [NSRange]

        init(_ input: DictationTextTaggerInput, includesApostrophe: (String) -> Bool) {
            text = input.text as NSString
            words = DictationWordSpan.tokenize(input.text, includesApostrophe: includesApostrophe)
            locks = input.lockedRanges
        }

        func hasSameWords(as other: Source) -> Bool {
            words.count == other.words.count && zip(words, other.words).allSatisfy { lhs, rhs in
                text.substring(with: lhs.range) == other.text.substring(with: rhs.range)
            }
        }

        func target(for edit: DictationTextTagEdit) -> NSRange? {
            let range: NSRange
            switch edit {
            case .replaceBoundary(let index, _):
                guard words.indices.contains(index), let gap = words[index].boundary else { return nil }
                range = gap
            case .setCasing(let index, _):
                guard words.indices.contains(index), !words[index].followsEllipsis else { return nil }
                range = words[index].range
            case .replaceSpan(let indices, _):
                guard indices.lowerBound >= 0, indices.upperBound <= words.count,
                      let target = span(words[indices], in: text) else { return nil }
                range = target
            }
            return locks.contains { NSIntersectionRange($0, range).length > 0 } ? nil : range
        }
    }

    /// A phrase can consume spaces between its words, never punctuation or line breaks.
    private static func span(_ words: ArraySlice<DictationWordSpan>, in text: NSString) -> NSRange? {
        guard let first = words.first, !first.followsEllipsis else { return nil }
        var end = NSMaxRange(first.range)
        for word in words.dropFirst() {
            let gap = text.substring(with: NSRange(end..<word.range.location))
            guard !gap.isEmpty, gap.allSatisfy({ $0 == " " }) else { return nil }
            end = NSMaxRange(word.range)
        }
        return NSRange(first.range.location..<end)
    }

    private static func cased(_ word: String, as casing: DictationWordCasing) -> String {
        switch casing {
        case .lowercase:
            return word.lowercased()
        case .capitalized:
            // Training uses str.capitalize(), which titlecases only the first scalar.
            guard let first = word.unicodeScalars.first else { return word }
            return first.properties.titlecaseMapping + String(word.unicodeScalars.dropFirst()).lowercased()
        case .allCaps:
            return word.uppercased()
        }
    }
}
