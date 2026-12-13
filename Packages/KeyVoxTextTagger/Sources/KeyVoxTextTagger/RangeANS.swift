import Foundation

/// Static frequency tables for the independent KVS2 spelling and reference streams.
/// The high eight bits of a 12-bit slot give a lower bound on its symbol.
struct RangeANS {
    private struct Entry {
        let symbol, start, end: Int
    }

    private static let precision = 12
    private static let total = 1 << precision
    private static let minimum = 1 << 23
    private let entries: [Entry]
    private let buckets: [UInt16]
    private let tables: [Int]

    init(_ raw: UnsafeRawBufferPointer, range: Range<Int>) throws {
        var cursor = range.lowerBound
        var entries = [Entry](), buckets = [UInt16]()
        var tables = [Int](repeating: -1, count: 267)
        let invalid = CocoaError(.fileReadCorruptFile)
        while cursor < range.upperBound {
            guard cursor+4 <= range.upperBound else { throw invalid }
            let context = Int(raw[cursor]) + 256*Int(raw[cursor+1])
            let count = Int(raw[cursor+2]) + 256*Int(raw[cursor+3])
            cursor += 4
            guard tables.indices.contains(context), tables[context] == -1,
                  (1...256).contains(count), cursor + 3*count <= range.upperBound else { throw invalid }
            tables[context] = buckets.count
            var start = 0, slot = 0
            for _ in 0..<count {
                let end = Int(raw[cursor+1]) + 256*Int(raw[cursor+2])
                guard end > start, end <= Self.total else { throw invalid }
                while slot < end {
                    guard let index = UInt16(exactly: entries.count) else { throw invalid }
                    buckets.append(index)
                    slot += Self.total / 256
                }
                entries.append(Entry(symbol: Int(raw[cursor]), start: start, end: end))
                start = end
                cursor += 3
            }
            guard start == Self.total else { throw invalid }
        }
        self.entries = entries
        self.buckets = buckets
        self.tables = tables
    }

    struct Reader {
        let books: RangeANS
        let data: UnsafeRawBufferPointer
        private var cursor, state: Int

        init(books: RangeANS, data: UnsafeRawBufferPointer, range: Range<Int>) throws {
            guard range.count >= 4, range.upperBound <= data.count else { throw CocoaError(.fileReadCorruptFile) }
            self.books = books
            self.data = UnsafeRawBufferPointer(rebasing: data[range])
            cursor = 4
            state = data.uint32(range.lowerBound)
            guard (minimum..<(minimum << 8)).contains(state) else { throw CocoaError(.fileReadCorruptFile) }
        }

        @inline(__always)
        private mutating func refill() throws {
            while state < minimum {
                guard cursor < data.count else { throw CocoaError(.fileReadCorruptFile) }
                state = (state << 8) | Int(data[cursor])
                cursor += 1
            }
        }

        @inline(__always)
        mutating func symbol(_ context: Int) throws -> Int {
            let slot = state & (total-1)
            let offset = books.tables[context]
            guard offset >= 0 else { throw CocoaError(.fileReadCorruptFile) }
            var index = Int(books.buckets[offset + (slot >> (precision-8))])
            while books.entries[index].end <= slot { index += 1 }
            let entry = books.entries[index]
            state = (entry.end-entry.start) * (state >> precision) + slot - entry.start
            try refill()
            return entry.symbol
        }

        mutating func bits(_ width: Int) throws -> Int {
            let value = state & ((1 << width)-1)
            state >>= width
            try refill()
            return value
        }

        func finish() throws {
            guard state == minimum, cursor == data.count else { throw CocoaError(.fileReadCorruptFile) }
        }
    }
}
