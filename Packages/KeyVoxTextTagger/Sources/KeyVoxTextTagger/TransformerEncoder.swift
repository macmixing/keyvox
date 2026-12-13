import Foundation

/// One workspace per tagger, serialized by its caller. Attention and the MLP
/// never run together, so their intermediates share the same allocation.
final class TransformerEncoder {
    private let workspace: Vector
    private let angles: Vector
    private let weights: TensorWeightFile

    init(_ weights: TensorWeightFile) {
        self.weights = weights
        let n = weights.context, d = weights.width, size = d / weights.heads
        workspace = .allocate(capacity: n * (2*d + max(3*d+n, 2*weights.inner)))
        angles = .allocate(capacity: n*size)
        for position in 0..<n {
            for i in stride(from: 0, to: size, by: 2) {
                let angle = Float(position) * powf(10000, -Float(i)/Float(size))
                angles[position*size+i] = cosf(angle)
                angles[position*size+i+1] = sinf(angle)
            }
        }
    }

    deinit {
        workspace.deallocate()
        angles.deallocate()
    }

    static func window(length: Int, range: Range<Int>, context: Int, stride: Int) -> Int {
        let last = max(0, length - context)
        // Balance the two margins. An anchored final window can be closer
        // than the last regular stride. Earlier windows win exact ties.
        let ideal = max(0, range.lowerBound + range.upperBound - context)
        let left = min(last, ideal / (2*stride) * stride)
        let right = min(last, left + stride)
        return abs(2*left-ideal) <= abs(2*right-ideal) ? left : right
    }

    func pool(_ ids: [Int], _ ranges: [Range<Int>], _ math: EncoderMath) -> [Float] {
        let n = weights.context, d = weights.width
        func best(_ range: Range<Int>) -> Int {
            Self.window(length: ids.count, range: range, context: n, stride: weights.stride)
        }
        var assignments = [Int: [(word: Int, token: Int)]]()
        for (index, range) in ranges.enumerated() {
            let start = best(range)
            let fits = start <= range.lowerBound && range.upperBound <= start+n
            // If no single window contains the word, balance each endpoint independently.
            for token in [range.lowerBound, range.upperBound-1] {
                let offset = fits ? start : best(token..<(token+1))
                assignments[offset, default: []].append((index, token))
            }
        }
        var pooled = [Float](repeating: 0, count: ranges.count*d)
        for (start, endpoints) in assignments {
            let window = ids[start..<min(ids.count, start+n)]
            forward(window, math)
            for (word, token) in endpoints {
                let row = (token-start)*d
                for j in 0..<d {
                    pooled[word*d+j] += workspace[row+j] * 0.5
                }
            }
        }
        return pooled
    }

    private func forward(_ ids: ArraySlice<Int>, _ math: EncoderMath) {
        let n = ids.count, d = weights.width, e = weights.embedding
        let state = workspace, normalized = state + n*d, shared = normalized + n*d
        let embeddings = math.half(weights.tokens)
        for (row, token) in ids.enumerated() {
            for j in 0..<e { normalized[row*e+j] = Float(embeddings[token*e+j]) }
        }
        math.linear(weights.projection, normalized, state, n)
        for layer in weights.layers {
            math.normalize(state, normalized, layer.attentionNorm, n)
            let q = shared, k = q + n*d, v = k + n*d, scores = v + n*d
            math.linear(layer.query, normalized, q, n)
            math.linear(layer.key, normalized, k, n)
            math.linear(layer.value, normalized, v, n)
            math.rotate(q, angles, n)
            math.rotate(k, angles, n)
            for head in 0..<weights.heads {
                let offset = head * (d / weights.heads)
                math.product(q+offset, k+offset, scores, count: n, transpose: true)
                for row in 0..<n { EncoderMath.softmax(scores+row*n, n) }
                math.product(scores, v+offset, normalized+offset, count: n, transpose: false)
            }
            math.linear(layer.output, normalized, shared, n)
            for i in 0..<(n*d) { state[i] += shared[i] }

            math.normalize(state, normalized, layer.feedNorm, n)
            let gate = shared, up = gate + n*weights.inner
            math.linear(layer.gate, normalized, gate, n)
            math.linear(layer.up, normalized, up, n)
            EncoderMath.swiglu(gate, up, n*weights.inner)
            math.linear(layer.down, gate, normalized, n)
            for i in 0..<(n*d) { state[i] += normalized[i] }
        }
        math.normalize(state, state, weights.norm, n)
    }
}
