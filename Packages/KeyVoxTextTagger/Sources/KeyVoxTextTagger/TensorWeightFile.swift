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
    let embedding, width, inner, heads, context, stride, profileSize: Int
    let tokens, norm, profile, margin: Int
    let projection, boundary, casing, sound: LinearWeight
    let layers: [EncoderBlock]
    let scratch: UnsafeMutablePointer<Float>

    let matrices: [LinearWeight]

    init(data: Data) throws {
        let invalid = CocoaError(.fileReadCorruptFile)
        guard data.count >= 40, data.prefix(4).elementsEqual("KVD1".utf8) else { throw invalid }
        self.data = data
        let shape = data.withUnsafeBytes { raw in (1...9).map { raw.uint32(4 * $0) } }
        let (e, d, f, count, h, n, step, p) = (shape[1], shape[2], shape[3], shape[4],
                                                shape[5], shape[6], shape[7], shape[8])
        guard shape[0] == SentencePieceTokenizer.vocabularySize, (2...128).contains(e), e.isMultiple(of: 2),
              (e...384).contains(d), (d...1024).contains(f), f.isMultiple(of: 2),
              count == 6, h == 6, d.isMultiple(of: 2*h), n == 256, step == 64,
              (2...64).contains(p), p.isMultiple(of: 2) else { throw invalid }
        (embedding, width, inner, heads, context, stride, profileSize) = (e, d, f, h, n, step, p)
        var cursor = 40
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
        profile = half(p)
        boundary = linear(3, d+p)
        casing = linear(4, d+p)
        sound = linear(e, d+p)
        margin = half(1)
        guard cursor == data.count else { throw invalid }
        matrices = [projection] + layers.flatMap { $0.matrices } + [boundary, casing, sound]
        #if canImport(Accelerate)
        scratch = .allocate(capacity: matrices.map { $0.rows * $0.columns }.max()!)
        #else
        scratch = .allocate(capacity: Int(KV_TILE_FLOATS))
        #endif
    }

    deinit { scratch.deallocate() }
}
