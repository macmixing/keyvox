/// Tells when a recognizer got stuck and wrote the same words again and again, which nobody wants back.
enum RecognizerLoop {
    /// Fewer repeated words than this in a row can be somebody who stresses a point.
    private static let repeatedWordMinimum = 6
    /// The longest sentence that is checked for coming back.
    private static let longestUnit = 40

    static func isIn(_ words: ArraySlice<RepairWordToken>) -> Bool {
        let words = words.map(\.normalized)
        return (1...longestUnit).contains { unit in
            var repeated = 0
            return words.indices.dropFirst(unit).contains { index in
                repeated = words[index] == words[index - unit] ? repeated + 1 : 0
                return repeated >= max(unit, repeatedWordMinimum)
            }
        }
    }
}
