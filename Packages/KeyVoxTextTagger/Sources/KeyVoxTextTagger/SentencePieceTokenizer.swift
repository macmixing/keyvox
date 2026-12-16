import Foundation

/// Unigram encoding for the identity-normalized KVU1 export.
final class SentencePieceTokenizer: Sendable {
    static let vocabularySize = 32_768
    private static let space = Array("\u{2581}".utf8)
    private let table: Data
    private let index: Index

    convenience init(url: URL) throws {
        try self.init(table: Data(contentsOf: url, options: .alwaysMapped))
    }

    init(table: Data) throws {
        self.table = table
        index = try table.withUnsafeBytes { try Index($0) }
    }

    func score(of id: Int) -> Float {
        guard (0..<Self.vocabularySize).contains(id) else { return index.unknownScore }
        return table.withUnsafeBytes { raw in
            Index.score(raw, at: Int(index.offset[id]))
        }
    }

    /// The supplied words are ordered, nonoverlapping UTF-16 spans of the original text.
    func encode(_ text: String, words: [NSRange]) -> (ids: [Int], ranges: [Range<Int>]) {
        guard !text.isEmpty else { return ([], []) }
        var bytes = Self.space
        bytes.reserveCapacity(text.utf8.count + Self.space.count * (words.count + 1))
        for byte in text.utf8 {
            if byte == UInt8(ascii: " ") {
                bytes.append(contentsOf: Self.space)
            } else {
                bytes.append(byte)
            }
        }
        return table.withUnsafeBytes { raw in
            bytes.withUnsafeBufferPointer { input in
                var path = bestPath(input, raw)
                return emit(input, path: &path, words: words)
            }
        }
    }

    private struct Step {
        var score: Float = -.infinity
        var id: UInt16 = 0
        var length: UInt8 = 0
    }

    private func bestPath(_ input: UnsafeBufferPointer<UInt8>, _ raw: UnsafeRawBufferPointer) -> [Step] {
        var path = [Step](repeating: Step(), count: input.count + 1)
        path[0].score = 0
        var start = 0
        while start < input.count {
            let base = path[start].score
            var next = start + 1
            while next < input.count && input[next] & 0xC0 == 0x80 { next += 1 }

            var hasScalar = false
            var hash = Index.seed
            for end in (start + 1)...input.count {
                hash = Index.advance(hash, input[end - 1])
                let bucket = Int(hash)
                var id = index.head[bucket]
                while id != 0 {
                    let offset = Int(index.offset[Int(id)])
                    let length = end - start
                    if raw[offset - 5] == length,
                       raw[offset..<(offset + length)].elementsEqual(input[start..<end]) {
                        let score = base + Index.score(raw, at: offset)
                        if path[end].length == 0 || score > path[end].score {
                            path[end] = Step(score: score, id: id, length: UInt8(length))
                        }
                        if end == next { hasScalar = true }
                        break
                    }
                    id = index.link[Int(id)]
                }
                if !index.canExtend[bucket] { break }
            }

            // SentencePiece penalizes a missing scalar once, then emits its individual bytes.
            if !hasScalar, path[next].length == 0 || base + index.unknownScore > path[next].score {
                path[next] = Step(score: base + index.unknownScore, length: UInt8(next - start))
            }
            start = next
        }
        return path
    }

    private func emit(_ input: UnsafeBufferPointer<UInt8>, path: inout [Step], words: [NSRange])
        -> ([Int], [Range<Int>]) {
        // Turn the winning backpointers around in place so byte IDs and word spans
        // can both be emitted in source order.
        var cursor = input.count
        var step = path[cursor]
        while cursor > 0 {
            cursor -= Int(step.length)
            swap(&step, &path[cursor])
        }

        var ids: [Int] = []
        ids.reserveCapacity(max(words.count, input.count / 4))
        var ranges = [Range<Int>](repeating: 0..<0, count: words.count)
        var word = 0
        var firstID = 0
        var position = -1 // The dummy leading marker has no source width.
        while cursor < input.count {
            let startID = ids.count
            let end = cursor + Int(path[cursor].length)
            if path[cursor].id == 0 {
                for byte in input[cursor..<end] { ids.append(Int(byte) + 1) }
            } else {
                ids.append(Int(path[cursor].id))
            }
            if word < words.count {
                let start = position
                // Escaping a space preserves its UTF-16 length. Supplementary
                // scalars occupy two code units, including on the byte fallback path.
                for byte in input[cursor..<end] where byte & 0xC0 != 0x80 {
                    position += byte >= 0xF0 ? 2 : 1
                }
                while word < words.count && words[word].location < position {
                    if words[word].location >= start { firstID = startID }
                    guard NSMaxRange(words[word]) <= position else { break }
                    ranges[word] = firstID..<ids.count
                    word += 1
                }
            }
            cursor = end
        }
        return (ids, ranges)
    }

    /// 320 KiB for the 32K vocabulary. Scores and piece bytes stay mapped.
    /// A prefix hash collision only extends the search. Matches always compare bytes.
    private struct Index {
        static let seed: UInt16 = 0x9DC5
        static func advance(_ hash: UInt16, _ byte: UInt8) -> UInt16 {
            // Low 16 bits of FNV-1a.
            (hash ^ UInt16(byte)) &* 0x0193
        }

        var head = [UInt16](repeating: 0, count: Int(UInt16.max) + 1)
        var canExtend = [Bool](repeating: false, count: Int(UInt16.max) + 1)
        var link = [UInt16](repeating: 0, count: vocabularySize)
        var offset = [UInt32](repeating: 0, count: vocabularySize)
        var unknownScore: Float = .infinity

        static func score(_ raw: UnsafeRawBufferPointer, at offset: Int) -> Float {
            let bits = raw.loadUnaligned(fromByteOffset: offset - 4, as: UInt32.self)
            return Float(bitPattern: UInt32(littleEndian: bits))
        }

        init(_ raw: UnsafeRawBufferPointer) throws {
            let invalid = CocoaError(.fileReadCorruptFile)
            guard raw.count >= 8, raw.prefix(4).elementsEqual("KVU1".utf8),
                  UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) == vocabularySize
            else { throw invalid }

            let hex = Array("0123456789ABCDEF".utf8)
            var cursor = 8
            for id in 0..<vocabularySize {
                guard cursor + 6 <= raw.count else { throw invalid }
                let type = raw[cursor]
                let length = Int(raw[cursor + 1])
                cursor += 6
                let score = Self.score(raw, at: cursor)
                guard length > 0, cursor + length <= raw.count, score.isFinite else { throw invalid }
                offset[id] = UInt32(cursor)
                let piece = raw[cursor..<(cursor + length)]
                switch id {
                case 0:
                    guard type == 2, piece.elementsEqual("<unk>".utf8) else { throw invalid }
                case 1...256:
                    guard type == 6, length == 6, piece.prefix(3).elementsEqual("<0x".utf8),
                          raw[cursor + 3] == hex[(id - 1) >> 4], raw[cursor + 4] == hex[(id - 1) & 15],
                          piece.last == UInt8(ascii: ">")
                    else { throw invalid }
                default:
                    guard type == 1 else { throw invalid }
                    unknownScore = min(unknownScore, score)
                    var hash = Self.seed
                    for i in piece.indices {
                        hash = Self.advance(hash, piece[i])
                        if i + 1 < piece.endIndex { canExtend[Int(hash)] = true }
                    }
                    link[id] = head[Int(hash)]
                    head[Int(hash)] = UInt16(id)
                }
                cursor += length
            }
            guard cursor == raw.count else { throw invalid }
            unknownScore -= 10 // SentencePiece Unigram's unknown penalty.
        }
    }
}
