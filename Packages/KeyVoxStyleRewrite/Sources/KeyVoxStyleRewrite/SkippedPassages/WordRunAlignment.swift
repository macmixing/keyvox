/// Aligns two word lists on the longest runs they share. A stretch missing from the second list
/// stays in one piece this way, where matching word by word would break it up on common words.
struct WordRunAlignment {
    struct Change: Equatable, Sendable {
        let source: Range<Int>
        let result: Range<Int>
    }

    private struct SharedRun {
        let source: Int
        let result: Int
        let count: Int
    }

    private let sourceCount: Int
    private let resultCount: Int
    /// For every source word, the places it appears in the result, in order.
    private let resultPositions: [[Int]]

    init(source: [String], result: [String]) {
        var positionsByWord: [String: [Int]] = [:]
        for (index, word) in result.enumerated() {
            positionsByWord[word, default: []].append(index)
        }
        sourceCount = source.count
        resultCount = result.count
        resultPositions = source.map { positionsByWord[$0] ?? [] }
    }

    /// The parts that differ, in order. At least one shared word separates two changes.
    func changes() -> [Change] {
        var changes: [Change] = []
        var source = 0
        var result = 0
        let end = SharedRun(source: sourceCount, result: resultCount, count: 0)

        for run in sharedRuns() + [end] {
            if source < run.source || result < run.result {
                changes.append(Change(source: source..<run.source, result: result..<run.result))
            }
            source = run.source + run.count
            result = run.result + run.count
        }
        return changes
    }

    private func sharedRuns() -> [SharedRun] {
        var runs: [SharedRun] = []
        var pending = [(source: 0..<sourceCount, result: 0..<resultCount)]
        var lengths = [Int](repeating: 0, count: resultCount + 1)
        var previousLengths = lengths

        while let area = pending.popLast() {
            guard let run = longestSharedRun(
                source: area.source,
                result: area.result,
                lengths: &lengths,
                previousLengths: &previousLengths
            ) else {
                continue
            }
            runs.append(run)

            let before = (source: area.source.lowerBound..<run.source, result: area.result.lowerBound..<run.result)
            let after = (
                source: (run.source + run.count)..<area.source.upperBound,
                result: (run.result + run.count)..<area.result.upperBound
            )
            for area in [before, after] where !area.source.isEmpty && !area.result.isEmpty {
                pending.append(area)
            }
        }
        return runs.sorted { $0.source < $1.source }
    }

    /// `lengths` and `previousLengths` hold the run length ending at each result word, shifted by one.
    /// Both arrive and leave zeroed, so one pair serves every search.
    private func longestSharedRun(
        source: Range<Int>,
        result: Range<Int>,
        lengths: inout [Int],
        previousLengths: inout [Int]
    ) -> SharedRun? {
        var best: SharedRun?

        for sourceIndex in source {
            for resultIndex in resultPositions[sourceIndex] where result.contains(resultIndex) {
                let count = previousLengths[resultIndex] + 1
                lengths[resultIndex + 1] = count
                if count > best?.count ?? 0 {
                    best = SharedRun(source: sourceIndex - count + 1, result: resultIndex - count + 1, count: count)
                }
            }
            if sourceIndex > source.lowerBound {
                clear(&previousLengths, at: resultPositions[sourceIndex - 1])
            }
            swap(&lengths, &previousLengths)
        }

        if let last = source.last {
            clear(&previousLengths, at: resultPositions[last])
        }
        return best
    }

    private func clear(_ lengths: inout [Int], at positions: [Int]) {
        for position in positions {
            lengths[position + 1] = 0
        }
    }
}
