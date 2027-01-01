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
    /// What each reading holds, apart from the rest since most readings are ruled out by it alone.
    private let kinds: [PhonemeKinds]
    /// The first reading with at least as many phonemes as the position, ending with the number of readings.
    private let firstReadingByCount: [Int]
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
        kinds = ordered.map { PhonemeKinds($0.phonemes) }
        self.phonemes = phonemes
        var firstReadingByCount: [Int] = []
        for (position, reading) in ordered.enumerated() {
            while firstReadingByCount.count <= reading.phonemes.count { firstReadingByCount.append(position) }
        }
        self.firstReadingByCount = firstReadingByCount + [ordered.count]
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
        let heardKinds = PhonemeKinds(heard)
        let leastCosts = PhonemeKinds.leastCosts
        let longestReading = firstReadingByCount.count - 2
        PhonemeCosts.substitutions.withUnsafeBufferPointer { substitutions in
            PhonemeCosts.gaps.withUnsafeBufferPointer { gaps in
                phonemes.withUnsafeBufferPointer { phonemes in
                    kinds.withUnsafeBufferPointer { kinds in
                        heard.withUnsafeBufferPointer { heard in
                            withUnsafeTemporaryAllocation(of: Int32.self, capacity: longestReading + 1) { row in
                                let alignment = PhonemeAlignment(substitutions: substitutions, gaps: gaps)
                                for turn in 0..<(2 * max(heard.count, longestReading)) {
                                    let count = nearestCountsFirst ? Self.count(near: heard.count, turn: turn) : turn + 1
                                    guard (1...longestReading).contains(count) else { continue }
                                    let longer = max(count, heard.count)
                                    /// The highest cost and number of unmatched phonemes, or nil when the count is out of reach.
                                    func limits() -> (cost: Int32, unmatched: Int)? {
                                        guard let minimum = minimumSimilarity(longer) else { return nil }
                                        let limit = Self.costLimit(longer: longer, minimumSimilarity: minimum)
                                        return leastCosts.mostUnmatched(lengthDifference: abs(count - heard.count), limit: limit)
                                            .map { (limit, $0) }
                                    }
                                    guard var (limit, mostUnmatched) = limits() else { continue }
                                    for position in firstReadingByCount[count]..<firstReadingByCount[count + 1]
                                    where heardKinds.unmatched(in: kinds[position]) <= mostUnmatched {
                                        let reading = readings[position]
                                        let start = Int(reading.start)
                                        guard let cost = alignment.cost(
                                            heard,
                                            UnsafeBufferPointer(rebasing: phonemes[start..<(start + count)]),
                                            limit: limit,
                                            row: row
                                        ) else { continue }
                                        let similarity = 1 - Double(cost) / Double(longer * Int(PhonemeCosts.whole))
                                        guard visit(reading, similarity, longer) else { return }
                                        guard let next = limits() else { break }
                                        (limit, mostUnmatched) = next
                                    }
                                }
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

    /// The closest readings so far and the closest similarity of any phrase without one.
    private struct Best {
        private var readings: [Reading] = []
        private(set) var similarity = 0.0
        private var runnerUpSimilarity = 0.0
        private var phonemeCount = 0

        mutating func add(_ reading: Reading, similarity: Double, phonemeCount: Int) {
            if similarity > self.similarity {
                if readings.contains(where: { $0.phrase != reading.phrase }) { runnerUpSimilarity = self.similarity }
                readings = [reading]
                self.similarity = similarity
                self.phonemeCount = phonemeCount
            } else if similarity == self.similarity {
                readings.append(reading)
            } else if !readings.contains(where: { $0.phrase == reading.phrase }) {
                runnerUpSimilarity = max(runnerUpSimilarity, similarity)
            }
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
