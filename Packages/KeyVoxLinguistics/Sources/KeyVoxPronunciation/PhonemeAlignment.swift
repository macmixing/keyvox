/// The cheapest way to turn one run of phonemes into another.
struct PhonemeAlignment {
    let substitutions: UnsafeBufferPointer<Int32>
    let gaps: UnsafeBufferPointer<Int32>

    /// The cost, or nil as soon as every alignment costs more than `limit`. `row` is working space
    /// for at least one number more than `second` has phonemes.
    func cost(
        _ first: UnsafeBufferPointer<Phoneme>,
        _ second: UnsafeBufferPointer<Phoneme>,
        limit: Int32,
        row: UnsafeMutableBufferPointer<Int32>
    ) -> Int32? {
        row[0] = 0
        for index in second.indices {
            row[index + 1] = row[index] + gaps[Int(second[index].rawValue)]
        }
        for phoneme in first {
            let gap = gaps[Int(phoneme.rawValue)]
            let pairs = Int(phoneme.rawValue) * PhonemeCosts.count
            var diagonal = row[0]
            row[0] += gap
            var least = row[0]
            for index in second.indices {
                let other = Int(second[index].rawValue)
                let cost = min(diagonal + substitutions[pairs + other], row[index + 1] + gap, row[index] + gaps[other])
                diagonal = row[index + 1]
                row[index + 1] = cost
                least = min(least, cost)
            }
            guard least <= limit else { return nil }
        }
        return row[second.count] <= limit ? row[second.count] : nil
    }
}
