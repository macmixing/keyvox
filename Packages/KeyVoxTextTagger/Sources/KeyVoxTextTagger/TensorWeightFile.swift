import Foundation
import CTextTaggerMath

struct LinearWeight {
    let offset, rows, columns: Int
    var scales: Int { offset + rows * columns }
}

struct EncoderBlock {
    let attentionNorm: Int
    let query, key, value, output: LinearWeight
    let feedNorm: Int
    let gate, up, down: LinearWeight

    var matrices: [LinearWeight] { [query, key, value, output, gate, up, down] }
}

/// Offsets stay valid for the lifetime of the mapping. No pointer escapes withUnsafeBytes.
final class TensorWeightFile {
    let data: Data
    let embedding, width, inner, heads, context, stride: Int
    let tokens, norm: Int
    let projection: LinearWeight
    let layers: [EncoderBlock]
    let boundary, casing: ResidualHead
    let scratch: UnsafeMutablePointer<Float>

    let matrices: [LinearWeight]

    init(data: Data) throws {
        let invalid = CocoaError(.fileReadCorruptFile)
        guard data.count >= 44, data.prefix(4).elementsEqual("KVD5".utf8) else { throw invalid }
        self.data = data
        let shape = data.withUnsafeBytes { raw in (1...10).map { raw.uint32(4 * $0) } }
        let (e, d, f, count, h, n, step) = (shape[1], shape[2], shape[3], shape[4], shape[5], shape[6], shape[7])
        guard shape[0] == SentencePieceTokenizer.vocabularySize, (2...128).contains(e), e.isMultiple(of: 2),
              (e...384).contains(d), (d...1024).contains(f), f.isMultiple(of: 2),
              count == 6, h == 6, d.isMultiple(of: 2*h), n == 256, step == 64,
              shape[8...].allSatisfy((1...1024).contains) else { throw invalid }
        (embedding, width, inner, heads, context, stride) = (e, d, f, h, n, step)
        var cursor = 44
        func half(_ length: Int) -> Int {
            defer { cursor += 2 * length }
            return cursor
        }
        func linear(_ rows: Int, _ columns: Int) -> LinearWeight {
            defer { cursor += rows * (columns + 2) }
            return LinearWeight(offset: cursor, rows: rows, columns: columns)
        }
        tokens = half(shape[0] * e)
        projection = linear(d, e)
        layers = (0..<count).map { _ in
            EncoderBlock(attentionNorm: half(d), query: linear(d,d), key: linear(d,d),
                         value: linear(d,d), output: linear(d,d), feedNorm: half(d),
                         gate: linear(f,d), up: linear(f,d), down: linear(d,f))
        }
        norm = half(d)
        // Each layer reads a constant after its words.
        func head(classes: Int, words: Int, hidden: Int) -> ResidualHead {
            ResidualHead(base: linear(classes, d + 1), up: linear(hidden, words * d + 1), down: linear(classes, hidden))
        }
        boundary = head(classes: 3, words: 3, hidden: shape[8])
        casing = head(classes: 2, words: 2, hidden: shape[9])
        guard cursor == data.count else { throw invalid }
        matrices = [projection] + layers.flatMap { $0.matrices } + boundary.matrices + casing.matrices
        scratch = .allocate(capacity: Int(KV_TILE_FLOATS))
    }

    deinit { scratch.deallocate() }
}
