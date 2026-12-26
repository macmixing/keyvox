/// Levenshtein distance between two short ASCII texts, working on a whole column of the edit table at once
/// (Myers' bit-parallel algorithm in Hyyrö's form).
enum ShortASCIIEditDistance {
    private static let maximumLength = UInt64.bitWidth
    private static let alphabetSize = 128
    // A carriage return and the line feed after it are one Swift character, so bytes would miscount them.
    private static let carriageReturn: UInt8 = 0x0D

    /// Returns the distance and the length of the longer text, or `nil` when either text is out of range.
    static func measure(_ lhs: String, _ rhs: String) -> (distance: Int, longerLength: Int)? {
        let measured = lhs.utf8.withContiguousStorageIfAvailable { lhsBytes in
            rhs.utf8.withContiguousStorageIfAvailable { rhsBytes in
                lhsBytes.count >= rhsBytes.count
                    ? distance(longer: lhsBytes, shorter: rhsBytes)
                    : distance(longer: rhsBytes, shorter: lhsBytes)
            } ?? nil
        } ?? nil
        return measured.map { (distance: $0, longerLength: max(lhs.utf8.count, rhs.utf8.count)) }
    }

    private static func distance(
        longer: UnsafeBufferPointer<UInt8>,
        shorter: UnsafeBufferPointer<UInt8>
    ) -> Int? {
        guard !shorter.isEmpty, longer.count <= maximumLength else { return nil }

        return withUnsafeTemporaryAllocation(of: UInt64.self, capacity: alphabetSize) { positionsByByte -> Int? in
            // Only the bytes that occur in either text are ever read back.
            for bytes in [longer, shorter] {
                for byte in bytes {
                    guard byte < alphabetSize, byte != carriageReturn else { return nil }
                    positionsByByte[Int(byte)] = 0
                }
            }
            for (index, byte) in longer.enumerated() {
                positionsByByte[Int(byte)] |= 1 << UInt64(index)
            }

            let lastPosition: UInt64 = 1 << UInt64(longer.count - 1)
            var increases = ~UInt64(0)
            var decreases: UInt64 = 0
            var distance = longer.count

            for byte in shorter {
                let matches = positionsByByte[Int(byte)]
                let verticalMatches = matches | decreases
                let diagonalMatches = (((matches & increases) &+ increases) ^ increases) | matches
                var horizontalIncreases = decreases | ~(diagonalMatches | increases)
                var horizontalDecreases = increases & diagonalMatches

                if horizontalIncreases & lastPosition != 0 { distance += 1 }
                if horizontalDecreases & lastPosition != 0 { distance -= 1 }

                horizontalIncreases = (horizontalIncreases << 1) | 1
                horizontalDecreases <<= 1
                increases = horizontalDecreases | ~(verticalMatches | horizontalIncreases)
                decreases = horizontalIncreases & verticalMatches
            }

            return distance
        }
    }
}
