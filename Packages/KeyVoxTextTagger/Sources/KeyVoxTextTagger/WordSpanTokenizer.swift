import Foundation
import KeyVoxCore

struct WordSpanTokenizer {
    let words: [DictationWordSpan]
    let locks: [NSRange]
    let text: NSString

    init(_ input: DictationTextTaggerInput, apostrophes: EdgeApostrophes) {
        text = input.text as NSString
        locks = input.lockedRanges
        words = DictationWordSpan.tokenize(input.text, includesApostrophe: apostrophes.spellings.contains)
    }

    func unlocked(_ range: NSRange) -> Bool {
        !locks.contains { NSIntersectionRange(range, $0).length > 0 }
    }

    /// Whether the word carries a capital first letter and no other.
    func isCapitalized(_ index: Int) -> Bool {
        isCapitalized(wordText(index))
    }

    func isCapitalized(_ word: String) -> Bool {
        guard let first = word.first, first.isUppercase else { return false }
        return word.dropFirst() == word.dropFirst().lowercased()
    }

    func gap(before index: Int) -> String {
        let start = index > 0 ? NSMaxRange(words[index - 1].range) : 0
        return text.substring(with: NSRange(start..<words[index].range.location))
    }

    func gap(after index: Int) -> String {
        let start = NSMaxRange(words[index].range)
        let end = index + 1 < words.count ? words[index + 1].range.location : text.length
        return text.substring(with: NSRange(start..<end))
    }

    func wordText(_ index: Int) -> String {
        text.substring(with: words[index].range)
    }
}
