import Accelerate
import Foundation

/// PocketTTS's speech transformer, run on the CPU straight from the installed model's weights.
///
/// Core ML's GPU engine copies a model's weights into temporary files on every load, which writes
/// them all to storage again. Reading them in place writes nothing, and one set of weights serves
/// both the voice and text prefill and the generation steps.
final class PocketTTSTransformer: @unchecked Sendable {
    /// What the transformer has read so far: each layer's keys and values, as
    /// `[layer][head][slot][value]`, and how many tokens went in.
    struct State: Sendable {
        fileprivate(set) var keys: [Float]
        fileprivate(set) var values: [Float]
        fileprivate(set) var position = 0

        init() {
            let count = Shape.layerCount * Shape.headCount * Shape.capacity * Shape.headDimension
            keys = [Float](repeating: 0, count: count)
            values = [Float](repeating: 0, count: count)
        }
    }

    private enum Shape {
        static let layerCount = PocketTTSConstants.kvCacheLayers
        static let capacity = PocketTTSConstants.kvCacheMaxLength
        static let dimension = PocketTTSConstants.transformerDimension
        static let latentDimension = PocketTTSConstants.latentDimension
        static let headCount = 16
        static let headDimension = dimension / headCount
        static let feedForwardDimension = 4 * dimension
        static let rotationCount = headDimension / 2
        static let layerStride = headCount * capacity * headDimension
    }

    private struct Layer {
        let attentionNormScale: UnsafePointer<Float>
        let attentionNormBias: UnsafePointer<Float>
        let queryKeyValue: UnsafePointer<Float>
        let attentionOutput: UnsafePointer<Float>
        let feedForwardNormScale: UnsafePointer<Float>
        let feedForwardNormBias: UnsafePointer<Float>
        let feedForwardInput: UnsafePointer<Float>
        let feedForwardOutput: UnsafePointer<Float>
    }

    private static let normEpsilon: Float = 1e-5

    private let weightFile: PocketTTSWeightFile
    private let layers: [Layer]
    private let latentInput: UnsafePointer<Float>
    private let outputNormScale: UnsafePointer<Float>
    private let outputNormBias: UnsafePointer<Float>
    private let endOfSpeech: UnsafePointer<Float>
    private let endOfSpeechBias: Float
    private let attentionScale: Float
    private let rotationFrequencies: UnsafePointer<Float>

    init(modelURL: URL) throws {
        let file = try PocketTTSWeightFile(modelURL: modelURL)
        let dimension = Shape.dimension
        layers = try (0..<Shape.layerCount).map { index in
            Layer(
                attentionNormScale: try file.values(named: "norm\(index)_1_weight", count: dimension),
                attentionNormBias: try file.values(named: "norm\(index)_1_bias", count: dimension),
                queryKeyValue: try file.values(named: "attn\(index)_in_proj_weight", count: 3 * dimension * dimension),
                attentionOutput: try file.values(named: "attn\(index)_out_proj_weight", count: dimension * dimension),
                feedForwardNormScale: try file.values(named: "norm\(index)_2_weight", count: dimension),
                feedForwardNormBias: try file.values(named: "norm\(index)_2_bias", count: dimension),
                feedForwardInput: try file.values(named: "linear\(index)_1_weight", count: Shape.feedForwardDimension * dimension),
                feedForwardOutput: try file.values(named: "linear\(index)_2_weight", count: Shape.feedForwardDimension * dimension)
            )
        }
        latentInput = try file.values(named: "input_linear_weight", count: dimension * Shape.latentDimension)
        outputNormScale = try file.values(named: "out_norm_weight", count: dimension)
        outputNormBias = try file.values(named: "out_norm_bias", count: dimension)
        endOfSpeech = try file.values(named: "out_eos_weight", count: dimension)
        rotationFrequencies = try file.values(named: "freqs_1", count: Shape.rotationCount)
        endOfSpeechBias = try file.scalar(named: "out_eos_bias")
        attentionScale = try file.scalar(named: "var_429")
        weightFile = file
    }

    /// Reads tokens into the state. `embeddings` holds one `transformerDimension` row per token.
    func prefill(embeddings: [Float], state: inout State) {
        let tokenCount = embeddings.count / Shape.dimension
        guard tokenCount > 0 else { return }
        // The state is a ring: tokens that would run past its end go in one at a time, so each
        // still sees the slot the next one overwrites.
        let fitsWithoutWrapping = state.position + tokenCount <= Shape.capacity
        let batch = fitsWithoutWrapping ? tokenCount : 1
        for start in stride(from: 0, to: tokenCount, by: batch) {
            var activations = Array(embeddings[(start * Shape.dimension)..<((start + batch) * Shape.dimension)])
            run(&activations, tokenCount: batch, needsOutput: false, state: &state)
        }
    }

    /// Reads one latent frame and returns the transformer's output for the next one.
    func generationStep(latent: [Float], state: inout State) -> (output: [Float], endOfSpeechLogit: Float) {
        var activations = [Float](repeating: 0, count: Shape.dimension)
        vDSP_mmul(latentInput, 1, latent, 1, &activations, 1, vDSP_Length(Shape.dimension), 1, vDSP_Length(Shape.latentDimension))
        run(&activations, tokenCount: 1, needsOutput: true, state: &state)
        var output = [Float](repeating: 0, count: Shape.dimension)
        Self.normalize(activations, rowCount: 1, scale: outputNormScale, bias: outputNormBias, into: &output)
        var logit: Float = 0
        vDSP_dotpr(output, 1, endOfSpeech, 1, &logit, vDSP_Length(Shape.dimension))
        return (output, logit + endOfSpeechBias)
    }

    /// Runs every layer on `tokenCount` rows of activations in place, adding them to the state.
    /// Without `needsOutput` the last layer only fills the state.
    private func run(_ activations: inout [Float], tokenCount: Int, needsOutput: Bool, state: inout State) {
        let dimension = Shape.dimension
        let rotations = rotationTable(from: state.position, tokenCount: tokenCount)
        var normalized = [Float](repeating: 0, count: tokenCount * dimension)
        var projected = [Float](repeating: 0, count: tokenCount * 3 * dimension)
        var attended = [Float](repeating: 0, count: tokenCount * dimension)
        var residual = [Float](repeating: 0, count: tokenCount * dimension)
        var expanded = [Float](repeating: 0, count: tokenCount * Shape.feedForwardDimension)
        var scratch = [Float](repeating: 0, count: 2 * tokenCount * Shape.feedForwardDimension)

        for (index, layer) in layers.enumerated() {
            Self.normalize(activations, rowCount: tokenCount, scale: layer.attentionNormScale, bias: layer.attentionNormBias, into: &normalized)
            Self.multiply(normalized, rowCount: tokenCount, by: layer.queryKeyValue, inputCount: dimension, outputCount: 3 * dimension, into: &projected, scratch: &scratch)
            attend(layer: index, projected: &projected, tokenCount: tokenCount, rotations: rotations, needsOutput: needsOutput || index + 1 < layers.count, state: &state, into: &attended)
            guard needsOutput || index + 1 < layers.count else { break }
            Self.multiply(attended, rowCount: tokenCount, by: layer.attentionOutput, inputCount: dimension, outputCount: dimension, into: &residual, scratch: &scratch)
            vDSP.add(activations, residual, result: &activations)
            Self.normalize(activations, rowCount: tokenCount, scale: layer.feedForwardNormScale, bias: layer.feedForwardNormBias, into: &normalized)
            Self.multiply(normalized, rowCount: tokenCount, by: layer.feedForwardInput, inputCount: dimension, outputCount: Shape.feedForwardDimension, into: &expanded, scratch: &scratch)
            Self.applyGELU(&expanded)
            Self.multiply(expanded, rowCount: tokenCount, by: layer.feedForwardOutput, inputCount: Shape.feedForwardDimension, outputCount: dimension, into: &residual, scratch: &scratch)
            vDSP.add(activations, residual, result: &activations)
        }
        state.position += tokenCount
    }

    private func attend(
        layer: Int,
        projected: inout [Float],
        tokenCount: Int,
        rotations: (cosines: [Float], sines: [Float]),
        needsOutput: Bool,
        state: inout State,
        into attended: inout [Float]
    ) {
        let dimension = Shape.dimension
        let headDimension = Shape.headDimension
        let firstPosition = state.position
        projected.withUnsafeMutableBufferPointer { projected in
            for token in 0..<tokenCount {
                let row = projected.baseAddress! + token * 3 * dimension
                // The query and the key turn by the token's position; the value does not.
                for head in 0..<(2 * Shape.headCount) {
                    Self.rotate(row + head * headDimension, by: rotations, token: token)
                }
            }
        }
        let slotCount = min(firstPosition + tokenCount, Shape.capacity)
        state.keys.withUnsafeMutableBufferPointer { keys in
            state.values.withUnsafeMutableBufferPointer { values in
                projected.withUnsafeBufferPointer { projected in
                    attended.withUnsafeMutableBufferPointer { attended in
                        var queries = [Float](repeating: 0, count: headDimension * tokenCount)
                        var scores = [Float](repeating: 0, count: slotCount * tokenCount)
                        var weights = [Float](repeating: 0, count: slotCount)
                        for head in 0..<Shape.headCount {
                            let headOffset = layer * Shape.layerStride + head * Shape.capacity * headDimension
                            let headKeys = keys.baseAddress! + headOffset
                            let headValues = values.baseAddress! + headOffset
                            for token in 0..<tokenCount {
                                let row = projected.baseAddress! + token * 3 * dimension + head * headDimension
                                let slot = (firstPosition + token) % Shape.capacity
                                (headKeys + slot * headDimension).update(from: row + dimension, count: headDimension)
                                (headValues + slot * headDimension).update(from: row + 2 * dimension, count: headDimension)
                                vDSP_mtrans(row, 1, &queries[token], vDSP_Stride(tokenCount), vDSP_Length(headDimension), 1)
                            }
                            guard needsOutput else { continue }
                            vDSP_mmul(headKeys, 1, queries, 1, &scores, 1, vDSP_Length(slotCount), vDSP_Length(tokenCount), vDSP_Length(headDimension))
                            for token in 0..<tokenCount {
                                let visibleCount = min(firstPosition + token + 1, Shape.capacity)
                                Self.softmax(of: scores, column: token, columnCount: tokenCount, count: visibleCount, scale: attentionScale, into: &weights)
                                vDSP_mmul(weights, 1, headValues, 1, attended.baseAddress! + token * dimension + head * headDimension, 1, 1, vDSP_Length(headDimension), vDSP_Length(visibleCount))
                            }
                        }
                    }
                }
            }
        }
    }

    private func rotationTable(from position: Int, tokenCount: Int) -> (cosines: [Float], sines: [Float]) {
        var angles = [Float](repeating: 0, count: tokenCount * Shape.rotationCount)
        for token in 0..<tokenCount {
            for index in 0..<Shape.rotationCount {
                angles[token * Shape.rotationCount + index] = rotationFrequencies[index] * Float(position + token)
            }
        }
        return (vForce.cos(angles), vForce.sin(angles))
    }

    private static func rotate(_ vector: UnsafeMutablePointer<Float>, by rotations: (cosines: [Float], sines: [Float]), token: Int) {
        for index in 0..<Shape.rotationCount {
            let cosine = rotations.cosines[token * Shape.rotationCount + index]
            let sine = rotations.sines[token * Shape.rotationCount + index]
            let real = vector[2 * index]
            let imaginary = vector[2 * index + 1]
            vector[2 * index] = real * cosine - imaginary * sine
            vector[2 * index + 1] = real * sine + imaginary * cosine
        }
    }

    private static func softmax(of scores: [Float], column: Int, columnCount: Int, count: Int, scale: Float, into weights: inout [Float]) {
        var scale = scale
        scores.withUnsafeBufferPointer { scores in
            vDSP_vsmul(scores.baseAddress! + column, columnCount, &scale, &weights, 1, vDSP_Length(count))
        }
        var maximum: Float = 0
        vDSP_maxv(weights, 1, &maximum, vDSP_Length(count))
        var shift = -maximum
        vDSP_vsadd(weights, 1, &shift, &weights, 1, vDSP_Length(count))
        var length = Int32(count)
        weights.withUnsafeMutableBufferPointer { vvexpf($0.baseAddress!, $0.baseAddress!, &length) }
        var sum: Float = 0
        vDSP_sve(weights, 1, &sum, vDSP_Length(count))
        vDSP_vsdiv(weights, 1, &sum, &weights, 1, vDSP_Length(count))
    }

    private static func normalize(_ rows: [Float], rowCount: Int, scale: UnsafePointer<Float>, bias: UnsafePointer<Float>, into result: inout [Float]) {
        let count = vDSP_Length(Shape.dimension)
        rows.withUnsafeBufferPointer { rows in
            result.withUnsafeMutableBufferPointer { result in
                for row in 0..<rowCount {
                    let input = rows.baseAddress! + row * Shape.dimension
                    let output = result.baseAddress! + row * Shape.dimension
                    var mean: Float = 0
                    vDSP_meanv(input, 1, &mean, count)
                    var negativeMean = -mean
                    vDSP_vsadd(input, 1, &negativeMean, output, 1, count)
                    var variance: Float = 0
                    vDSP_measqv(output, 1, &variance, count)
                    var inverseDeviation = 1 / sqrtf(variance + normEpsilon)
                    vDSP_vsmul(output, 1, &inverseDeviation, output, 1, count)
                    vDSP_vma(output, 1, scale, 1, bias, 1, output, 1, count)
                }
            }
        }
    }

    /// `rows * transpose(matrix)`: each row through a layer stored as `[outputCount][inputCount]`.
    private static func multiply(
        _ rows: [Float],
        rowCount: Int,
        by matrix: UnsafePointer<Float>,
        inputCount: Int,
        outputCount: Int,
        into result: inout [Float],
        scratch: inout [Float]
    ) {
        let rowLength = vDSP_Length(rowCount)
        guard rowCount > 1 else {
            vDSP_mmul(matrix, 1, rows, 1, &result, 1, vDSP_Length(outputCount), 1, vDSP_Length(inputCount))
            return
        }
        scratch.withUnsafeMutableBufferPointer { scratch in
            let columns = scratch.baseAddress!
            let product = columns + rowCount * Shape.feedForwardDimension
            vDSP_mtrans(rows, 1, columns, 1, vDSP_Length(inputCount), rowLength)
            vDSP_mmul(matrix, 1, columns, 1, product, 1, vDSP_Length(outputCount), rowLength, vDSP_Length(inputCount))
            vDSP_mtrans(product, 1, &result, 1, rowLength, vDSP_Length(outputCount))
        }
    }

    private static func applyGELU(_ values: inout [Float]) {
        values.withUnsafeMutableBufferPointer { values in
            for index in values.indices {
                let value = values[index]
                values[index] = 0.5 * value * (1 + erff(value * Float(0.5).squareRoot()))
            }
        }
    }
}
