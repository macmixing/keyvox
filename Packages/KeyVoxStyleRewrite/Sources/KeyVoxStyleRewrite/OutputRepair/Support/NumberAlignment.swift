/// Pairs every number of a rewrite with the dictated number it stands for.
struct NumberAlignment {
    struct Pair {
        /// More than one when the rewrite made one number out of several.
        let dictated: ClosedRange<Int>
        /// Whether the rewrite says the same amount.
        let isSameAmount: Bool
    }

    /// The pair of each rewritten number, or nil when no dictated number clearly belongs to it.
    let pairs: [Pair?]

    init(dictated: [SpokenNumber], rewritten: [SpokenNumber]) {
        // The longest run of equal numbers in the same order. A price goes with a price when it can choose.
        var scores = Array(repeating: Array(repeating: 0, count: dictated.count + 1), count: rewritten.count + 1)
        func score(_ row: Int, _ column: Int) -> Int {
            guard dictated[column].matches(rewritten[row]) else { return 0 }
            return (dictated[column].symbol == nil) == (rewritten[row].symbol == nil) ? 3 : 2
        }
        for row in rewritten.indices.reversed() {
            for column in dictated.indices.reversed() {
                let same = score(row, column)
                scores[row][column] = max(
                    scores[row + 1][column],
                    scores[row][column + 1],
                    same == 0 ? 0 : same + scores[row + 1][column + 1]
                )
            }
        }

        var pairs: [Pair?] = Array(repeating: nil, count: rewritten.count)
        var row = 0, column = 0, gap = (row: 0, column: 0)
        func pairGap(before row: Int, _ column: Int) {
            let missing = row - gap.row
            if missing == column - gap.column {
                for offset in 0..<missing {
                    pairs[gap.row + offset] = Pair(dictated: gap.column + offset...gap.column + offset, isSameAmount: false)
                }
            } else if missing == 1, gap.column < column {
                pairs[gap.row] = Pair(dictated: gap.column...column - 1, isSameAmount: false)
            }
        }
        while row < rewritten.count, column < dictated.count {
            let same = score(row, column)
            if same > 0, scores[row][column] == same + scores[row + 1][column + 1] {
                pairGap(before: row, column)
                pairs[row] = Pair(dictated: column...column, isSameAmount: true)
                row += 1
                column += 1
                gap = (row, column)
            } else if scores[row][column] == scores[row + 1][column] {
                row += 1
            } else {
                column += 1
            }
        }
        pairGap(before: rewritten.count, dictated.count)

        // A rewrite that moved a sentence still says its numbers.
        var free = Set(dictated.indices).subtracting(pairs.compactMap { $0 }.filter(\.isSameAmount).flatMap(\.dictated))
        for row in rewritten.indices where pairs[row]?.isSameAmount != true {
            guard let match = free.sorted().first(where: { dictated[$0].matches(rewritten[row]) }) else { continue }
            pairs[row] = Pair(dictated: match...match, isSameAmount: true)
            free.remove(match)
        }
        self.pairs = pairs
    }
}
