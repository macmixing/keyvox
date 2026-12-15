import Foundation

/// Whether a re-decode of the audio around a chunk join still puts a sentence mark between the words
/// on either side of the join.
public enum DictationSeamRedecodeVerdict {
    /// Words on each side of the join matched against the window text.
    static let contextWords = 12
    /// How far the matched words may sit from the join, and how many extra words the window may hold there.
    static let maximumAnchorDistance = 2
    private static let terminals: Set<Character> = [".", "?", "!"]

    /// For the chunk joins of a paragraphs rendering, true when the window text joins the sentences.
    /// False when it keeps a mark, when the join has no text, or when the window text does not hold the
    /// join's words near it: a re-decode ran and did not confirm the join. `redecodeTexts` holds one
    /// entry per blank line of the rendering, in order; a join takes the entry of the last blank line
    /// before its word. Without re-decode texts, or when they do not match the blank lines one for one,
    /// no join gets a verdict.
    public static func verdicts(
        paragraphsText: String,
        chunkJoinWordIndices: IndexSet,
        redecodeTexts: [String?],
        includesApostrophe: (String) -> Bool
    ) -> [Int: Bool] {
        let source = paragraphsText as NSString
        let blankLines = blankLineLocations(in: source)
        guard !redecodeTexts.isEmpty, blankLines.count == redecodeTexts.count else { return [:] }
        let spans = DictationWordSpan.tokenize(paragraphsText, includesApostrophe: includesApostrophe)
        let words = spans.map { source.substring(with: $0.range) }
        var verdicts: [Int: Bool] = [:]
        for join in chunkJoinWordIndices {
            guard join > 0, join < words.count,
                  let blankLine = blankLines.lastIndex(where: { $0 < spans[join].range.location }) else { continue }
            let text = redecodeTexts[blankLine]
            let left = Array(words[max(0, join - contextWords)..<join])
            let right = Array(words[join..<min(words.count, join + contextWords)])
            verdicts[join] = text.flatMap {
                joinsSentences(left: left, right: right, window: $0, includesApostrophe: includesApostrophe)
            } ?? false
        }
        return verdicts
    }

    static func joinsSentences(
        left: [String],
        right: [String],
        window: String,
        includesApostrophe: (String) -> Bool
    ) -> Bool? {
        let text = window as NSString
        let spans = DictationWordSpan.tokenize(window, includesApostrophe: includesApostrophe)
        let source = (left + right).map(key)
        let target = spans.map { key(text.substring(with: $0.range)) }
        let matches = commonSubsequence(source, target)
        let lastLeft = left.count - 1, firstRight = left.count
        guard let anchorLeft = matches.keys.filter({ $0 <= lastLeft }).max(),
              let anchorRight = matches.keys.filter({ $0 >= firstRight }).min(),
              let leftTarget = matches[anchorLeft], let rightTarget = matches[anchorRight],
              rightTarget > leftTarget,
              lastLeft - anchorLeft <= maximumAnchorDistance,
              anchorRight - firstRight <= maximumAnchorDistance,
              (rightTarget - leftTarget - 1) - ((lastLeft - anchorLeft) + (anchorRight - firstRight))
                <= maximumAnchorDistance
        else { return nil }
        let gapStart = NSMaxRange(spans[leftTarget].range)
        let gap = text.substring(with: NSRange(gapStart..<spans[rightTarget].range.location))
        return !gap.contains(where: terminals.contains)
    }

    private static func blankLineLocations(in text: NSString) -> [Int] {
        var locations: [Int] = []
        var searched = NSRange(location: 0, length: text.length)
        while case let found = text.range(of: DictationChunkAssembly.blankLine, options: [], range: searched),
              found.location != NSNotFound {
            locations.append(found.location)
            searched = NSRange(location: NSMaxRange(found), length: text.length - NSMaxRange(found))
        }
        return locations
    }

    private static func key(_ word: String) -> String {
        word.replacingOccurrences(of: "’", with: "'").folding(options: .caseInsensitive, locale: nil)
    }

    /// Source index to target index for one longest common subsequence.
    private static func commonSubsequence(_ a: [String], _ b: [String]) -> [Int: Int] {
        guard !a.isEmpty, !b.isEmpty else { return [:] }
        var lengths = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var pairs: [Int: Int] = [:]
        var i = 0, j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                pairs[i] = j
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return pairs
    }
}
