import Foundation

/// Binary search over the first UTF-8 key in each independently front-coded block.
/// Each record holds a shared prefix length, arity, terminated suffix and UInt24 IDs.
struct SoundAlikeCandidateResolver {
    let apostrophes: Set<String>
    private let data: Data
    private let block, count, maxWords, offsets, records: Int

    init(data: Data) throws {
        self.data = data
        let invalid = CocoaError(.fileReadCorruptFile)
        guard data.count >= 20, data.prefix(4).elementsEqual("KVS1".utf8) else { throw invalid }
        let header = data.withUnsafeBytes { raw in (1...4).map { raw.uint32(4*$0) } }
        block = header[0]
        count = header[1]
        maxWords = header[2]
        offsets = 20 + header[3]
        guard block > 0, count > 0, maxWords > 0 else { throw invalid }
        records = offsets + 4*((count+block-1)/block)
        guard records < data.count else { throw invalid }
        apostrophes = Set(String(decoding: data[20..<offsets], as: UTF8.self).split(separator: "\n").map(String.init))
        // Validate once before allowing unchecked random access to mapped records.
        try data.withUnsafeBytes { raw in
            var cursor = records, length = 0
            for i in 0..<count {
                guard cursor + 2 < raw.count else { throw invalid }
                if i % block == 0 {
                    guard records + raw.uint32(offsets + 4*(i/block)) == cursor else { throw invalid }
                    length = 0
                }
                let shared = Int(raw[cursor]), choices = Int(raw[cursor+1])
                guard shared <= length, choices <= 8 else { throw invalid }
                cursor += 2
                let start = cursor
                while cursor < raw.count && raw[cursor] != 0 { cursor += 1 }
                length = shared + cursor - start
                cursor += 1
                guard length > 0, cursor + 3*choices <= raw.count else { throw invalid }
                for _ in 0..<choices {
                    guard Self.id(raw, cursor) < count else { throw invalid }
                    cursor += 3
                }
            }
            guard cursor == raw.count else { throw invalid }
        }
    }

    private static func id(_ raw: UnsafeRawBufferPointer, _ at: Int) -> Int {
        Int(raw[at]) | (Int(raw[at+1]) << 8) | (Int(raw[at+2]) << 16)
    }

    func choices(for key: String) -> [String] {
        data.withUnsafeBytes { raw in
            func start(_ group: Int) -> Int { records + raw.uint32(offsets + 4*group) }
            func read(_ cursor: inout Int, _ bytes: inout [UInt8]) -> Range<Int> {
                bytes.removeLast(bytes.count - Int(raw[cursor]))
                let n = Int(raw[cursor+1])
                cursor += 2
                while raw[cursor] != 0 {
                    bytes.append(raw[cursor])
                    cursor += 1
                }
                cursor += 1
                defer { cursor += n*3 }
                return cursor..<(cursor+n*3)
            }
            var low = 0, high = (count+block-1)/block
            var bytes = [UInt8]()
            let target = Array(key.utf8)
            while low+1 < high {
                let mid = (low+high)/2
                var cursor = start(mid)
                _ = read(&cursor, &bytes)
                if target.lexicographicallyPrecedes(bytes) { high = mid } else { low = mid }
            }
            var cursor = start(low)
            for _ in 0..<min(block, count-low*block) {
                let refs = read(&cursor, &bytes)
                if bytes == target {
                    return stride(from: refs.lowerBound, to: refs.upperBound, by: 3).map { offset in
                        let id = Self.id(raw, offset)
                        var position = start(id/block)
                        for _ in 0...(id%block) { _ = read(&position, &bytes) }
                        return String(decoding: bytes, as: UTF8.self)
                    }
                }
                if target.lexicographicallyPrecedes(bytes) { break }
            }
            return []
        }
    }

    func matches(_ input: WordSpanTokenizer, visit: (Range<Int>, String, [String]) -> Void) {
        let words = input.words
        for first in words.indices where input.eligible(first) {
            var key = input.key(first)
            for last in first..<min(first+maxWords, words.count) {
                if last > first {
                    let gap = NSRange(NSMaxRange(words[last-1].range)..<words[last].range.location)
                    guard input.source.substring(with: gap) == " ", input.unlocked(gap), input.eligible(last) else { break }
                    key += " " + input.key(last)
                }
                let candidates = choices(for: key)
                if !candidates.isEmpty { visit(first..<(last+1), key, candidates) }
            }
        }
    }
}
