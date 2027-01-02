/// Finds which of many phrases sounds most like something heard. Each phrase may have several
/// readings, and its closest one counts.
public struct SoundAlikeIndex: Sendable {
    public struct Candidate: Sendable {
        /// The phrase's position in the list the index was built from.
        public let phrase: Int
        /// Whether the phrase's likeliest reading is the one that matched.
        public let isLikeliestReading: Bool
    }

    public struct Match: Sendable {
        /// Every phrase that is equally close, in the order of the list.
        public let candidates: [Candidate]
        /// The phonemes of the first candidate's reading.
        public let phonemes: [Phoneme]
        /// From 1 for the same phonemes down.
        public let similarity: Double
        /// The closest similarity of any other phrase, or 0 when none reaches the minimum. It is the
        /// similarity itself when the candidates sound different from each other.
        public let runnerUpSimilarity: Double
        /// The phonemes of the longer side, which is what the similarity is a share of.
        public let phonemeCount: Int
    }

    private struct Reading: Sendable {
        let phrase: Int32
        let start: Int32
        let count: Int32
        let isLikeliest: Bool
    }

    /// Ordered by phoneme count, and by phrase within a count.
    private let readings: [Reading]
    /// The first reading with at least as many phonemes as the position, ending with the number of readings.
    private let firstReadingByCount: [Int]
    /// The readings of each phoneme count, in groups that are compared at once.
    private let alignmentsByCount: [[PhonemeAlignment]]
    private let phonemes: [Phoneme]

    /// `readingsByPhrase` lists each phrase's readings, the likeliest first.
    public init(readingsByPhrase: [[[Phoneme]]]) {
        let ordered = readingsByPhrase.enumerated()
            .flatMap { phrase, readings in
                readings.enumerated().map { (phrase: phrase, rank: $0.offset, phonemes: $0.element) }
            }
            .filter { !$0.phonemes.isEmpty }
            .enumerated()
            .sorted { ($0.element.phonemes.count, $0.offset) < ($1.element.phonemes.count, $1.offset) }
            .map(\.element)
        var phonemes: [Phoneme] = []
        readings = ordered.map { reading in
            defer { phonemes += reading.phonemes }
            return Reading(
                phrase: Int32(reading.phrase),
                start: Int32(phonemes.count),
                count: Int32(reading.phonemes.count),
                isLikeliest: reading.rank == 0
            )
        }
        self.phonemes = phonemes
        var firstReadingByCount: [Int] = []
        for (position, reading) in ordered.enumerated() {
            while firstReadingByCount.count <= reading.phonemes.count { firstReadingByCount.append(position) }
        }
        let starts = firstReadingByCount + [ordered.count]
        self.firstReadingByCount = starts
        alignmentsByCount = firstReadingByCount.indices.map { count in
            stride(from: starts[count], to: starts[count + 1], by: PhonemeAlignment.width).map { start in
                let group = ordered[start..<min(start + PhonemeAlignment.width, starts[count + 1])]
                return PhonemeAlignment(readings: group.map { $0.phonemes[...] }, count: count)
            }
        }
    }

    /// The phrase that sounds most like `heard`, when any reaches `minimumSimilarity`. Without the
    /// runner-up, whose similarity is 0 then, it is much faster, since every phrase that is further
    /// away than the closest so far is ruled out early.
    public func closest(
        to heard: ArraySlice<Phoneme>,
        minimumSimilarity: Double,
        findsRunnerUp: Bool = true
    ) -> Match? {
        var best = Best()
        forEachReading(
            near: heard,
            nearestCountsFirst: !findsRunnerUp,
            minimumSimilarity: { _ in findsRunnerUp ? minimumSimilarity : max(minimumSimilarity, best.similarity) }
        ) { reading, similarity, phonemeCount in
            best.add(reading, similarity: similarity, phonemeCount: phonemeCount)
            return true
        }
        return best.match(in: self, findsRunnerUp: findsRunnerUp)
    }

    /// Whether any phrase reaches the minimum for its `phonemeCount`, where nil is out of reach.
    /// Much faster than finding the closest one with a lower minimum, and the answer is mostly no.
    public func hasMatch(for heard: ArraySlice<Phoneme>, minimumSimilarity: (Int) -> Double?) -> Bool {
        var hasMatch = false
        forEachReading(near: heard, minimumSimilarity: minimumSimilarity) { _, _, _ in
            hasMatch = true
            return false
        }
        return hasMatch
    }

    /// Visits the readings that reach the minimum for their phoneme count until `visit` returns false.
    /// A visit may raise the minimum for the readings after it.
    private func forEachReading(
        near heard: ArraySlice<Phoneme>,
        nearestCountsFirst: Bool = false,
        minimumSimilarity: (Int) -> Double?,
        _ visit: (Reading, _ similarity: Double, _ phonemeCount: Int) -> Bool
    ) {
        guard !heard.isEmpty, !readings.isEmpty else { return }
        let leastGap = PhonemeCosts.gaps.min() ?? 0
        let longestReading = firstReadingByCount.count - 2
        PhonemeCosts.gaps.withUnsafeBufferPointer { gaps in
            heard.withUnsafeBufferPointer { heard in
                withUnsafeTemporaryAllocation(of: PhonemeAlignment.Costs.self, capacity: longestReading + 1) { row in
                    for turn in 0..<(2 * max(heard.count, longestReading)) {
                        let count = nearestCountsFirst ? Self.count(near: heard.count, turn: turn) : turn + 1
                        guard (1...longestReading).contains(count) else { continue }
                        let longer = max(count, heard.count)
                        /// The highest cost, or nil when the difference in length alone costs more.
                        func highestCost() -> Int16? {
                            guard let minimum = minimumSimilarity(longer) else { return nil }
                            let limit = Self.costLimit(longer: longer, minimumSimilarity: minimum)
                            guard limit >= leastGap * Int32(abs(count - heard.count)) else { return nil }
                            return Int16(min(limit, Int32(PhonemeAlignment.highestCost) - 1))
                        }
                        guard var limit = highestCost() else { continue }
                        let end = firstReadingByCount[count + 1]
                        var start = firstReadingByCount[count]
                        for alignment in alignmentsByCount[count] {
                            let group = start..<min(start + PhonemeAlignment.width, end)
                            start = group.upperBound
                            guard let costs = alignment.costs(of: heard, limit: limit, gaps: gaps, row: row)
                            else { continue }
                            for position in group {
                                let cost = costs[position - group.lowerBound]
                                guard cost <= limit else { continue }
                                let similarity = 1 - Double(cost) / Double(longer * Int(PhonemeCosts.whole))
                                guard visit(readings[position], similarity, longer) else { return }
                                guard let next = highestCost() else { break }
                                limit = next
                            }
                        }
                    }
                }
            }
        }
    }

    /// The counts in turn: the same one first, then one more, one less, two more, and so on.
    private static func count(near count: Int, turn: Int) -> Int {
        turn.isMultiple(of: 2) ? count - turn / 2 : count + (turn + 1) / 2
    }

    /// A cost is a whole number, and the margin keeps one that meets the minimum exactly.
    private static func costLimit(longer: Int, minimumSimilarity: Double) -> Int32 {
        Int32(((1 - minimumSimilarity) * Double(longer * Int(PhonemeCosts.whole)) + 0.001).rounded(.down))
    }

    private func phonemes(of reading: Reading) -> ArraySlice<Phoneme> {
        phonemes[Int(reading.start)..<Int(reading.start + reading.count)]
    }

    /// The closest readings so far and how close each phrase comes.
    private struct Best {
        private var readings: [Reading] = []
        private(set) var similarity = 0.0
        private var phonemeCount = 0
        private var similarityByPhrase: [Int32: Double] = [:]

        mutating func add(_ reading: Reading, similarity: Double, phonemeCount: Int) {
            similarityByPhrase[reading.phrase] = max(similarityByPhrase[reading.phrase] ?? 0, similarity)
            if similarity > self.similarity {
                readings = [reading]
                self.similarity = similarity
                self.phonemeCount = phonemeCount
            } else if similarity == self.similarity {
                readings.append(reading)
            }
        }

        /// A phrase counts with its closest reading, so a worse one of a candidate is no runner-up.
        private var runnerUpSimilarity: Double {
            similarityByPhrase.values.filter { $0 < similarity }.max() ?? 0
        }

        func match(in index: SoundAlikeIndex, findsRunnerUp: Bool) -> Match? {
            guard let first = readings.min(by: { $0.phrase < $1.phrase }) else { return nil }
            let phonemes = index.phonemes(of: first)
            let soundAlike = readings.allSatisfy { $0.phrase == first.phrase || index.phonemes(of: $0) == phonemes }
            let likeliest = Set(readings.filter(\.isLikeliest).map(\.phrase))
            return Match(
                candidates: Set(readings.map(\.phrase)).sorted().map {
                    Candidate(phrase: Int($0), isLikeliestReading: likeliest.contains($0))
                },
                phonemes: Array(phonemes),
                similarity: similarity,
                runnerUpSimilarity: !findsRunnerUp ? 0 : soundAlike ? runnerUpSimilarity : similarity,
                phonemeCount: phonemeCount
            )
        }
    }
}
