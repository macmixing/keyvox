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
        let attention = n * (4*d + max(n, d))
        let feedForward = 2*n*d + 2*weights.stride*weights.inner
        workspace = .allocate(capacity: max(attention, feedForward))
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

    func pool(_ ids: [Int], _ ranges: ArraySlice<Range<Int>>, _ math: EncoderMath,
              activeWindow: inout Int?) -> [Float] {
        let n = weights.context, d = weights.width
        func best(_ range: Range<Int>) -> Int {
            Self.window(length: ids.count, range: range, context: n, stride: weights.stride)
        }
        var pooled = [Float](repeating: 0, count: ranges.count*d)
        for (index, range) in ranges.enumerated() {
            let start = best(range)
            let fits = start <= range.lowerBound && range.upperBound <= start+n
            // If no single window contains the word, balance each endpoint independently.
            for token in [range.lowerBound, range.upperBound-1] {
                let offset = fits ? start : best(token..<(token+1))
                if activeWindow != offset {
                    forward(ids[offset..<min(ids.count, offset+n)], math)
                    activeWindow = offset
                }
                let row = (token-offset)*d
                for j in 0..<d {
                    pooled[index*d+j] += workspace[row+j] * 0.5
                }
            }
        }
        return pooled
    }

    private func forward(_ ids: ArraySlice<Int>, _ math: EncoderMath) {
        let n = ids.count, d = weights.width, e = weights.embedding
        let state = workspace, normalized = state + n*d
        let embeddings = math.half(weights.tokens)
        for (row, token) in ids.enumerated() {
            for j in 0..<e { normalized[row*e+j] = Float(embeddings[token*e+j]) }
        }
        math.linear(weights.projection, normalized, state, n)
        for layer in weights.layers {
            math.normalize(state, normalized, layer.attentionNorm, n)
            // Once Q, K and V are projected, the input can hold one score
            // matrix. Each completed head overwrites only its own queries.
            let scores = normalized, q = scores + n*max(n, d), k = q + n*d, v = k + n*d
            math.linear(layer.query, normalized, q, n)
            math.linear(layer.key, normalized, k, n)
            math.linear(layer.value, normalized, v, n)
            math.rotate(q, angles, n)
            math.rotate(k, angles, n)
            for head in 0..<weights.heads {
                let offset = head * (d / weights.heads)
                math.product(q+offset, k+offset, scores, count: n, transpose: true)
                for row in 0..<n { EncoderMath.softmax(scores+row*n, n) }
                math.product(scores, v+offset, q+offset, count: n, transpose: false)
            }
            math.linear(layer.output, q, normalized, n)
            for i in 0..<(n*d) { state[i] += normalized[i] }

            math.normalize(state, normalized, layer.feedNorm, n)
            // SwiGLU operates independently per token. Bound its temporary
            // activations to a single stride, including on full windows.
            for start in stride(from: 0, to: n, by: weights.stride) {
                let rows = min(weights.stride, n-start)
                let input = normalized + start*d
                let gate = normalized + n*d, up = gate + rows*weights.inner
                math.linear(layer.gate, input, gate, rows)
                math.linear(layer.up, input, up, rows)
                EncoderMath.swiglu(gate, up, rows*weights.inner)
                math.linear(layer.down, gate, input, rows)
            }
            for i in 0..<(n*d) { state[i] += normalized[i] }
        }
        math.normalize(state, state, weights.norm, n)
    }
}
