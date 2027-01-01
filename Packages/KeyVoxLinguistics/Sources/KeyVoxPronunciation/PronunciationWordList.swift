import Foundation

/// Words in byte order, one on a line, in a file that is mapped rather than read, so they take no
/// memory of their own.
struct PronunciationWordList: Sendable {
    private static let newline = UInt8(ascii: "\n")

    private let list: Data

    init(contentsOf url: URL) throws {
        list = try Data(contentsOf: url, options: .alwaysMapped)
    }

    func contains(_ word: String) -> Bool {
        let word = Array(word.utf8)
        return list.withUnsafeBytes { bytes in
            var low = 0
            var high = bytes.count
            while low < high {
                var start = (low + high) / 2
                var end = start
                while start > low, bytes[start - 1] != Self.newline { start -= 1 }
                while end < high, bytes[end] != Self.newline { end += 1 }
                let line = bytes[start..<end]
                if line.elementsEqual(word) { return true }
                if line.lexicographicallyPrecedes(word) {
                    low = end + 1
                } else {
                    high = start
                }
            }
            return false
        }
    }
}
