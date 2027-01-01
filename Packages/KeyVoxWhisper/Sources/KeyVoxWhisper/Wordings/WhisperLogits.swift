import Foundation

/// The answer of the decoder at one step: a number for every token of the vocabulary.
struct WhisperLogits {
    /// Small enough for a register, since the compiler only then turns the work on it into single
    /// instructions. This runs at every step of a transcription.
    private typealias Lane = SIMD4<Float>
    private typealias Counts = SIMD4<Int32>

    /// How many lanes are gone through at once.
    private static let lanesPerBlock = 4
    private static let blockLength = lanesPerBlock * Lane.scalarCount

    /// Logits this far below the largest one add nothing to the sum.
    private static let negligibleDistance: Float = 24

    private let values: UnsafeBufferPointer<Float>

    init(_ values: UnsafeBufferPointer<Float>) {
        self.values = values
    }

    subscript(token: Int) -> Float { values[token] }

    var largest: Float {
        var first = Lane(repeating: -.infinity)
        var (second, third, fourth) = (first, first, first)
        for position in stride(from: 0, to: blocksEnd, by: Self.blockLength) {
            first = larger(first, lane(0, at: position))
            second = larger(second, lane(1, at: position))
            third = larger(third, lane(2, at: position))
            fourth = larger(fourth, lane(3, at: position))
        }
        let largest = larger(larger(first, second), larger(third, fourth)).max()
        return values[blocksEnd...].reduce(largest, max)
    }

    func count(above least: Float) -> Int {
        var first = Counts()
        var (second, third, fourth) = (first, first, first)
        for position in stride(from: 0, to: blocksEnd, by: Self.blockLength) {
            first &+= marks(0, at: position, above: least)
            second &+= marks(1, at: position, above: least)
            third &+= marks(2, at: position, above: least)
            fourth &+= marks(3, at: position, above: least)
        }
        let count = Int((first &+ second &+ third &+ fourth).wrappedSum())
        return count + values[blocksEnd...].count { $0 > least }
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
        for position in stride(from: 0, to: blocksEnd, by: Self.blockLength) {
            let marks = marks(0, at: position, above: least) | marks(1, at: position, above: least)
                | marks(2, at: position, above: least) | marks(3, at: position, above: least)
            guard marks.wrappedSum() > 0 else { continue }
            for token in position..<(position + Self.blockLength) where values[token] > least { body(token, values[token]) }
        }
        for token in blocksEnd..<values.count where values[token] > least { body(token, values[token]) }
    }

    private var blocksEnd: Int { values.count - values.count % Self.blockLength }

    @inline(__always)
    private func lane(_ index: Int, at position: Int) -> Lane {
        UnsafeRawPointer(values.baseAddress! + position + index * Lane.scalarCount).loadUnaligned(as: Lane.self)
    }

    @inline(__always)
    private func larger(_ one: Lane, _ other: Lane) -> Lane {
        one.replacing(with: other, where: other .> one)
    }

    /// One for each number above `least`, zero for the others.
    @inline(__always)
    private func marks(_ index: Int, at position: Int, above least: Float) -> Counts {
        Counts().replacing(with: Counts(repeating: 1), where: lane(index, at: position) .> Lane(repeating: least))
    }
}
