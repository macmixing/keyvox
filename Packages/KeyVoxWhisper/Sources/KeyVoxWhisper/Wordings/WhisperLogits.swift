import Foundation

/// The answer of the decoder at one step: a number for every token of the vocabulary.
struct WhisperLogits {
    private typealias Block = SIMD16<Float>

    /// Logits this far below the largest one add nothing to the sum.
    private static let negligibleDistance: Float = 24

    private let values: UnsafeBufferPointer<Float>

    init(_ values: UnsafeBufferPointer<Float>) {
        self.values = values
    }

    subscript(token: Int) -> Float { values[token] }

    var largest: Float {
        var largest = Block(repeating: -.infinity)
        let end = blockCount * Block.scalarCount
        for position in stride(from: 0, to: end, by: Block.scalarCount) {
            largest = pointwiseMax(largest, block(at: position))
        }
        return values[end...].reduce(largest.max(), max)
    }

    /// What to take off a logit to get its log probability.
    var normalizer: Float {
        let largest = largest
        var sum = 0.0
        forEach(above: largest - Self.negligibleDistance) { _, logit in sum += exp(Double(logit - largest)) }
        return largest + Float(log(sum))
    }

    /// A whole block without one is passed over at once, which is nearly all of them.
    @inline(__always)
    func forEach(above least: Float, _ body: (_ token: Int, _ logit: Float) -> Void) {
        let end = blockCount * Block.scalarCount
        for position in stride(from: 0, to: end, by: Block.scalarCount)
        where any(block(at: position) .> least) {
            for token in position..<(position + Block.scalarCount) where values[token] > least { body(token, values[token]) }
        }
        for token in end..<values.count where values[token] > least { body(token, values[token]) }
    }

    private var blockCount: Int { values.count / Block.scalarCount }

    @inline(__always)
    private func block(at position: Int) -> Block {
        UnsafeRawPointer(values.baseAddress! + position).loadUnaligned(as: Block.self)
    }
}
