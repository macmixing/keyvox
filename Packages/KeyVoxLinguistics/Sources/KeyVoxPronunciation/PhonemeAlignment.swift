/// The cheapest way to turn one run of phonemes into each of several others of the same length.
///
/// Comparing that many at once takes hardly longer than comparing one.
struct PhonemeAlignment: Sendable {
    typealias Costs = SIMD8<Int16>

    static let width = Costs.scalarCount
    /// Costs stop rising here, so that no further one can overflow.
    static let highestCost: Int16 = 30_000

    let count: Int
    /// What each phoneme costs to be heard as the one at each position, the positions of a phoneme
    /// next to each other, and then what the positions cost to be missed.
    private let costs: [Costs]
    /// The least that each phoneme costs wherever it is heard, and then the least a position costs to be missed.
    private let leastCosts: [Costs]

    /// `readings` are at least one and at most `width` runs of `count` phonemes each.
    init(readings: [ArraySlice<Phoneme>], count: Int) {
        self.count = count
        func costs(_ cost: (Phoneme) -> Int32) -> [Costs] {
            (0..<count).map { position in
                (0..<Self.width).reduce(into: Costs()) { costs, lane in
                    // Without a run of its own, a lane repeats the last one, to be ruled out with it.
                    let reading = readings[min(lane, readings.count - 1)]
                    costs[lane] = Int16(cost(reading[reading.startIndex + position]))
                }
            }
        }
        self.costs = Phoneme.allCases.flatMap { heard in
            costs { PhonemeCosts.substitutions[Int(heard.rawValue) * PhonemeCosts.count + Int($0.rawValue)] }
        } + costs { PhonemeCosts.gaps[Int($0.rawValue)] }
        let all = self.costs
        leastCosts = (0...PhonemeCosts.count).map { phoneme in
            let gap = phoneme < PhonemeCosts.count ? Int16(PhonemeCosts.gaps[phoneme]) : Self.highestCost
            return all[(phoneme * count)..<((phoneme + 1) * count)].reduce(Costs(repeating: gap), Self.lower)
        }
    }

    /// The cost for each of the runs, or nil as soon as every alignment of all of them costs more than
    /// `limit`. `row` is working space for at least one number more than `count`.
    func costs(
        of heard: UnsafeBufferPointer<Phoneme>,
        limit: Int16,
        gaps: UnsafeBufferPointer<Int32>,
        row: UnsafeMutableBufferPointer<Costs>
    ) -> Costs? {
        // What the phonemes so far may have cost, when those to come cost the least they can.
        var left = heard.reduce(Costs(repeating: limit)) { $0 &- leastCosts[Int($1.rawValue)] }
        let missedCount = Int16(max(0, count - heard.count))
        guard any(left .>= leastCosts[PhonemeCosts.count] &* Costs(repeating: missedCount)) else { return nil }
        return costs.withUnsafeBufferPointer { costs in
            let missed = UnsafeBufferPointer(rebasing: costs[(PhonemeCosts.count * count)...])
            row[0] = Costs()
            let highest = Costs(repeating: Self.highestCost)
            for position in 0..<count { row[position + 1] = Self.lower(row[position] &+ missed[position], highest) }
            for phoneme in heard {
                let gap = Costs(repeating: Int16(gaps[Int(phoneme.rawValue)]))
                let start = Int(phoneme.rawValue) * count
                var diagonal = row[0]
                var last = Self.lower(diagonal &+ gap, highest)
                var least = last
                row[0] = last
                for position in 0..<count {
                    let above = row[position + 1]
                    last = Self.lower(
                        Self.lower(diagonal &+ costs[start + position], above &+ gap),
                        Self.lower(last &+ missed[position], highest)
                    )
                    diagonal = above
                    row[position + 1] = last
                    least = Self.lower(least, last)
                }
                left &+= leastCosts[Int(phoneme.rawValue)]
                guard any(least .<= left) else { return nil }
            }
            return row[count]
        }
    }

    @inline(__always)
    private static func lower(_ first: Costs, _ second: Costs) -> Costs {
        first.replacing(with: second, where: second .< first)
    }
}
