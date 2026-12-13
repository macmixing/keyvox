import Foundation
import KeyVoxCore

struct WordSpanTokenizer {
    let source: NSString
    let words: [DictationWordSpan]
    let locks: [NSRange]

    init(_ input: DictationTextTaggerInput, resolver: SoundAlikeCandidateResolver) {
        source = input.text as NSString
        locks = input.lockedRanges
        words = DictationWordSpan.tokenize(input.text, includesApostrophe: resolver.apostrophes.contains)
    }

    func unlocked(_ range: NSRange) -> Bool {
        !locks.contains { NSIntersectionRange(range, $0).length > 0 }
    }

    func eligible(_ index: Int) -> Bool {
        let word = words[index]
        return !word.followsEllipsis && unlocked(word.range)
    }

    func key(_ index: Int) -> String {
        source.substring(with: words[index].range).replacingOccurrences(of: "’", with: "'")
    }
}
