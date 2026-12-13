import Foundation

struct SoundAlikeCandidateResolver {
    let index: CandidateIndex
    var apostrophes: Set<String> { index.apostrophes }

    init(data: Data) throws {
        index = try CandidateIndex(data: data)
    }

    func matches(_ input: WordSpanTokenizer, starts: Range<Int>? = nil,
                 visit: (Range<Int>, String, [String]) -> Void) {
        let words = input.words
        for first in starts ?? words.indices where input.eligible(first) {
            var key = input.key(first)
            for last in first..<min(first+index.maxWords, words.count) {
                if last > first {
                    let gap = NSRange(NSMaxRange(words[last-1].range)..<words[last].range.location)
                    guard input.source.substring(with: gap) == " ", input.unlocked(gap), input.eligible(last) else { break }
                    key += " " + input.key(last)
                }
                guard let (candidates, extend) = try? index.lookup(key) else { break }
                if !candidates.isEmpty { visit(first..<(last+1), key, candidates) }
                if !extend { break }
            }
        }
    }
}
