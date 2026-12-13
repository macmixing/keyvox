import Foundation

/// Each block has independently decodable names and links. Resolving an ID
/// needs only the name stream. A miss never touches the ranked links.
struct CandidateBlock {
    private var names: RangeANS.Reader
    private var links: RangeANS.Reader
    private(set) var folded = [UInt8]()
    private var capitals = [Int]()
    private var repeated = false

    init(books: RangeANS, raw: UnsafeRawBufferPointer, start: Int, split: Int, end: Int) throws {
        guard start <= split, split <= end else { throw CocoaError(.fileReadCorruptFile) }
        names = try RangeANS.Reader(books: books, data: raw, range: start..<split)
        links = try RangeANS.Reader(books: books, data: raw, range: split..<end)
    }

    mutating func nextKey() throws {
        let shared = try names.symbol(0), suffix = try names.symbol(1)
        guard shared <= folded.count, (1..<255).contains(shared+suffix) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        repeated = shared == folded.count && suffix == 0
        folded.removeLast(folded.count-shared)
        for _ in 0..<suffix {
            folded.append(UInt8(try names.symbol(11 + Int(folded.last ?? 0))))
        }
        capitals.removeAll(keepingCapacity: true)
        let casing = try names.symbol(2)
        if casing == 255 {
            for i in folded.indices where try names.bits(1) != 0 { capitals.append(i) }
        } else if casing > 0 {
            capitals.append(casing-1)
        }
        for i in capitals {
            guard folded.indices.contains(i), (97...122).contains(folded[i]) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
    }

    var key: [UInt8] {
        var value = folded
        for index in capitals { value[index] -= 32 }
        return value
    }

    /// Decode in rank order. Small deltas reference the source or the previous
    /// target. A repeated target can point back to a prior row and rank instead.
    mutating func nextRow(id: Int, count: Int, rows: inout [[Int]]) throws {
        let variant = repeated ? 1 : 0
        let length = try links.symbol(3 + variant)
        let invalid = CocoaError(.fileReadCorruptFile)
        guard length <= 8 else { throw invalid }
        var row = [Int]()
        row.reserveCapacity(length)
        for rank in 0..<length {
            let code = try links.symbol(5 + (rank == 0 ? 0 : 2) + variant)
            if code >= 64 {
                let previous = rows.count - (code-64)
                let slot = try links.symbol(9 + variant)
                guard rows.indices.contains(previous), rows[previous].indices.contains(slot) else { throw invalid }
                row.append(rows[previous][slot])
            } else {
                let width = code % 32
                guard (1...23).contains(width), code < 32 || !row.isEmpty else { throw invalid }
                let payload = try links.bits(width)
                let distance = (1 << (width-1)) + (payload >> 1)
                let origin = code < 32 ? id : row[rank-1]
                let target = origin + (payload & 1 == 0 ? distance : -distance)
                guard (0..<count).contains(target) else { throw invalid }
                row.append(target)
            }
        }
        rows.append(row)
    }

    func finish() throws {
        try names.finish()
        try links.finish()
    }
}
