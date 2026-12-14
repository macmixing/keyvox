import Foundation
import KeyVoxCore

struct WordSpanTokenizer {
    let words: [DictationWordSpan]
    let locks: [NSRange]

    init(_ input: DictationTextTaggerInput, apostrophes: EdgeApostrophes) {
        locks = input.lockedRanges
        words = DictationWordSpan.tokenize(input.text, includesApostrophe: apostrophes.spellings.contains)
    }

    func unlocked(_ range: NSRange) -> Bool {
        !locks.contains { NSIntersectionRange(range, $0).length > 0 }
    }

    func eligible(_ index: Int) -> Bool {
        let word = words[index]
        return !word.followsEllipsis && unlocked(word.range)
    }
}
