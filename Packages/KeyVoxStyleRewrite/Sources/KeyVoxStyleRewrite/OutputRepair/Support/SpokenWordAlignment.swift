import Foundation

/// Lines up the dictated words with the rewritten ones and lists the stretches that differ. Whole stretches are
/// matched before single words, so a lost sentence stays one change instead of being cut up by small common words.
enum SpokenWordAlignment {
    struct Change: Equatable {
        /// The dictated words the rewrite replaced or left out.
        let spoken: Range<Int>
        /// The words the rewrite has in their place.
        let written: Range<Int>
    }

    static func changes(from spoken: [RepairWordToken], to written: [RepairWordToken]) -> [Change] {
        var numberByWord: [String: Int] = [:]
        func number(_ token: RepairWordToken) -> Int {
            if let number = numberByWord[token.normalized] { return number }
            numberByWord[token.normalized] = numberByWord.count
            return numberByWord.count - 1
        }
        let spokenWords = spoken.map(number)
        let writtenWords = written.map(number)
        guard spokenWords != writtenWords else { return [] }

        var changes: [Change] = []
        var spokenEnd = 0
        var writtenEnd = 0
        for block in matchingBlocks(spokenWords, writtenWords, wordCount: numberByWord.count) {
            append(spokenEnd..<block.spoken, writtenEnd..<block.written, to: &changes)
            spokenEnd = block.spoken + block.length
            writtenEnd = block.written + block.length
        }
        append(spokenEnd..<spoken.count, writtenEnd..<written.count, to: &changes)
        return changes
    }

    private static func append(_ spoken: Range<Int>, _ written: Range<Int>, to changes: inout [Change]) {
        guard !spoken.isEmpty || !written.isEmpty else { return }
        changes.append(Change(spoken: spoken, written: written))
    }

    // MARK: Matching

    private struct Block {
        var spoken: Int
        var written: Int
        var length: Int
    }

    private static func matchingBlocks(_ spoken: [Int], _ written: [Int], wordCount: Int) -> [Block] {
        var positions = [[Int]](repeating: [], count: wordCount)
        for (index, word) in written.enumerated() { positions[word].append(index) }
        // Length of the match that ends at each rewritten word, shifted by one so the first word has a neighbour.
        var lengths = [Int](repeating: 0, count: written.count + 1)

        func longestBlock(_ spokenRange: Range<Int>, _ writtenRange: Range<Int>) -> Block {
            var best = Block(spoken: spokenRange.lowerBound, written: writtenRange.lowerBound, length: 0)
            var previousWord: Int?
            for spokenIndex in spokenRange {
                let word = spoken[spokenIndex]
                // Going backwards keeps the neighbour's length from the previous dictated word until it is read.
                var updated: [(index: Int, length: Int)] = []
                for writtenIndex in positions[word].reversed() where writtenRange.contains(writtenIndex) {
                    let length = writtenIndex > writtenRange.lowerBound ? lengths[writtenIndex] + 1 : 1
                    updated.append((writtenIndex, length))
                }
                if let previousWord { for index in positions[previousWord] { lengths[index + 1] = 0 } }
                for (writtenIndex, length) in updated.reversed() {
                    lengths[writtenIndex + 1] = length
                    if length > best.length {
                        best = Block(
                            spoken: spokenIndex - length + 1,
                            written: writtenIndex - length + 1,
                            length: length
                        )
                    }
                }
                previousWord = word
            }
            if let previousWord { for index in positions[previousWord] { lengths[index + 1] = 0 } }
            return best
        }

        var blocks: [Block] = []
        var pending = [(0..<spoken.count, 0..<written.count)]
        while let (spokenRange, writtenRange) = pending.popLast() {
            guard !spokenRange.isEmpty, !writtenRange.isEmpty else { continue }
            let block = longestBlock(spokenRange, writtenRange)
            guard block.length > 0 else { continue }
            blocks.append(block)
            pending.append((spokenRange.lowerBound..<block.spoken, writtenRange.lowerBound..<block.written))
            pending.append((
                (block.spoken + block.length)..<spokenRange.upperBound,
                (block.written + block.length)..<writtenRange.upperBound
            ))
        }
        return blocks.sorted { $0.spoken < $1.spoken }
    }
}
