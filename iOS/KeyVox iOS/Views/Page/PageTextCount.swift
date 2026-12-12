import Foundation

/// Counts the plain text of an editable page. Characters are user-visible grapheme clusters.
nonisolated struct PageTextCount: Equatable {
    let characters: Int
    let words: Int

    init(_ text: String) {
        characters = text.count
        var wordCount = 0
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: [.byWords, .substringNotRequired]) {
            _, _, _, _ in wordCount += 1
        }
        words = wordCount
    }
}
