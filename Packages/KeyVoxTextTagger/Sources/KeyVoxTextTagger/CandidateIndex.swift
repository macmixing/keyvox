import Foundation

/// KVS2 block directory. Validate the complete file once and retain just the
/// first folded prefix of each block to narrow the binary search.
struct CandidateIndex {
    let apostrophes: Set<String>
    let maxWords: Int
    private let data: Data
    private let books: RangeANS
    private let count, step, offsets, records: Int
    private var prefixes = [UInt64]()

    init(data: Data) throws {
        let invalid = CocoaError(.fileReadCorruptFile)
        guard data.count >= 24, data.prefix(4).elementsEqual("KVS2".utf8) else { throw invalid }
        self.data = data
        let fields = data.withUnsafeBytes { raw in (1...5).map { raw.uint32(4*$0) } }
        step = fields[0]
        count = fields[1]
        maxWords = fields[2]
        let start = 24 + fields[3], end = start + fields[4]
        offsets = end
        guard (1...191).contains(step), count > 0, maxWords > 0 else { throw invalid }
        records = end + 6*((count+step-1)/step)
        guard records < data.count else { throw invalid }
        apostrophes = Set(String(decoding: data[24..<start], as: UTF8.self).split(separator: "\n").map(String.init))
        books = try data.withUnsafeBytes { try RangeANS($0, range: start..<end) }
        var anchors = [UInt64]()
        var previous = [UInt8]()
        try enumerate { id, key, row in
            let folded = Self.fold(key)
            guard !folded.lexicographicallyPrecedes(previous), !row.contains(id) else { throw invalid }
            if id % step == 0 { anchors.append(Self.prefix(folded)) }
            previous = folded
        }
        prefixes = anchors
    }

    private static func fold(_ key: [UInt8]) -> [UInt8] {
        key.map { (65...90).contains($0) ? $0+32 : $0 }
    }

    private static func prefix(_ bytes: [UInt8]) -> UInt64 {
        var result: UInt64 = 0
        for i in 0..<min(8, bytes.count) { result |= UInt64(bytes[i]) << (56-8*i) }
        return result
    }

    private func block(_ raw: UnsafeRawBufferPointer, _ group: Int) throws -> CandidateBlock {
        let entry = offsets + 6*group
        let start = records + raw.uint32(entry)
        let split = start + Int(raw[entry+4]) + 256*Int(raw[entry+5])
        let end = entry+6 == records ? raw.count : records + raw.uint32(entry+6)
        return try CandidateBlock(books: books, raw: raw, start: start, split: split, end: end)
    }

    func enumerate(_ visit: (Int, [UInt8], [Int]) throws -> Void) throws {
        try data.withUnsafeBytes { raw in
            for first in stride(from: 0, to: count, by: step) {
                var reader = try block(raw, first/step)
                var rows = [[Int]]()
                for id in first..<min(first+step, count) {
                    try reader.nextKey()
                    try reader.nextRow(id: id, count: count, rows: &rows)
                    try visit(id, reader.key, rows[id-first])
                }
                try reader.finish()
            }
        }
    }

    private func group(_ raw: UnsafeRawBufferPointer, _ folded: [UInt8], _ key: [UInt8]) throws -> Int {
        let prefix = Self.prefix(folded)
        var low = 0, high = prefixes.count
        while low+1 < high {
            let mid = (low+high)/2
            if prefix == prefixes[mid] {
                var reader = try block(raw, mid)
                try reader.nextKey()
                if folded.lexicographicallyPrecedes(reader.folded) ||
                    (folded == reader.folded && key.lexicographicallyPrecedes(reader.key)) {
                    high = mid
                } else {
                    low = mid
                }
            } else if prefix < prefixes[mid] {
                high = mid
            } else {
                low = mid
            }
        }
        return low
    }

    func lookup(_ phrase: String) throws -> (choices: [String], extend: Bool) {
        try data.withUnsafeBytes { raw in
            let key = Array(phrase.utf8), folded = Self.fold(key)
            let group = try group(raw, folded, key)
            let first = group * step, end = min(first+step, count)
            var reader = try block(raw, group)
            var matched: Int?
            var extend = end < count
            for id in first..<end {
                try reader.nextKey()
                if reader.folded == folded {
                    if reader.key == key { matched = id }
                } else if folded.lexicographicallyPrecedes(reader.folded) {
                    // A longer phrase must start with these bytes. At block
                    // boundaries the following block may still contain it.
                    extend = reader.folded.starts(with: folded)
                    break
                }
            }
            guard let matched else { return ([], extend) }
            var ranks = try block(raw, group)
            var rows = [[Int]]()
            for id in first...matched {
                try ranks.nextKey()
                try ranks.nextRow(id: id, count: count, rows: &rows)
            }
            let choices = try rows[matched-first].map { target in
                var candidate = try block(raw, target/step)
                for _ in 0...(target%step) { try candidate.nextKey() }
                return String(decoding: candidate.key, as: UTF8.self)
            }
            return (choices, extend)
        }
    }
}
