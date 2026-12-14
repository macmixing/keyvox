#if canImport(Darwin)
import Foundation
import KeyVoxCore
import CTextTaggerMath
@testable import KeyVoxTextTagger

struct ParityProbe {
    let directory: URL

    func run() throws -> String {
        try [
            projections(), attentionProducts(),
            compare("reference.json", words: 40),
            compare("windows.json", words: 240),
            compare("fallback.json", words: 1)
        ].joined(separator: "\nTAGGER ")
    }

    private func require(_ condition: Bool, _ report: String = "Mismatched parity fixture") throws {
        guard condition else {
            throw NSError(domain: "TaggerParity", code: 1, userInfo: [NSLocalizedDescriptionKey: report])
        }
    }

    private struct Reference: Decodable {
        let text: String
        let ids: [Int]
        let logits, probabilities: [Float]
        let matches: Int
    }

    private func compare(_ filename: String, words: Int) throws -> String {
        let model = try DictationTextTagger(directory: directory)
        let fixture = try JSONDecoder().decode(Reference.self, from: Data(
            contentsOf: directory.appendingPathComponent(filename)))
        let input = DictationTextTaggerInput(text: fixture.text, localeContext: .init(asrLanguageCode: "en"))
        let spans = WordSpanTokenizer(input, resolver: model.resolver)
        try require(spans.words.count == words)
        if words > model.weights.stride || words == 1 {
            try require(fixture.ids.count > model.weights.context)
        } else {
            try require(fixture.ids.count == 60)
        }
        try require(model.tokenizer.encode(input.text, words: spans.words.map(\.range)).ids == fixture.ids)
        var matches = 0
        model.resolver.matches(spans) { _, _, _ in matches += 1 }
        try require(matches == fixture.matches)
        var logits = [Float](), probabilities = [Float]()
        _ = model.infer(input) { row, distribution in
            logits += row
            probabilities += distribution
        }
        func error(_ actual: [Float], _ expected: [Float]) -> Float {
            guard actual.count == expected.count, actual.allSatisfy(\.isFinite) else { return .infinity }
            return zip(actual, expected).map { abs($0 - $1) }.max() ?? .infinity
        }
        let logit = error(logits, fixture.logits), probability = error(probabilities, fixture.probabilities)
        let report = "logits=\(logits.count) max_logit=\(logit) max_probability=\(probability)"
        try require(logit <= 1e-3 && probability <= 5e-4, report)
        return report
    }

    private func attentionProducts() throws -> String {
        let weights = try DictationTextTagger(directory: directory).weights
        let data = try Data(contentsOf: directory.appendingPathComponent("attention.f32"))
        let n = 60, d = weights.width, head = d/weights.heads
        let length = n * (3*d + n + head)
        guard data.count == length * MemoryLayout<Float>.stride else { throw CocoaError(.fileReadCorruptFile) }
        var inputs = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        var maxScore: Float = 0, maxMix: Float = 0
        weights.data.withUnsafeBytes { raw in
            let math = EncoderMath(weights: weights, bytes: raw)
            inputs.withUnsafeMutableBufferPointer { values in
                let q = values.baseAddress!, k = q+n*d, v = k+n*d
                let ref = v+n*d, mixed = ref+n*n
                let scores = Vector.allocate(capacity: n*n)
                defer { scores.deallocate() }
                math.product(q, k, scores, count: n, transpose: true)
                for i in 0..<(n*n) {
                    let delta = abs(scores[i]-ref[i])
                    maxScore = delta.isFinite ? max(delta, maxScore) : .infinity
                }
                for i in 0..<n { EncoderMath.softmax(ref+i*n, n) }
                math.product(ref, v, q, count: n, transpose: false)
                for i in 0..<n {
                    for j in 0..<head {
                        let delta = abs(q[i*d+j]-mixed[i*head+j])
                        maxMix = delta.isFinite ? max(delta, maxMix) : .infinity
                    }
                }
            }
        }
        let report = "attention=\(maxScore),\(maxMix)"
        try require(maxScore <= 1e-5 && maxMix <= 1e-5, report)
        return report
    }

    private func projections() throws -> String {
        let weights = try DictationTextTagger(directory: directory).weights
        let fixture = try Data(contentsOf: directory.appendingPathComponent("gemm.bin"), options: .alwaysMapped)
        let rows = 7
        var maxima = [Float](repeating: 0, count: 3)
        try weights.data.withUnsafeBytes { raw in
            let math = EncoderMath(weights: weights, bytes: raw)
            try fixture.withUnsafeBytes { bytes in
                let values = bytes.bindMemory(to: Float.self)
                var cursor = 0
                for w in weights.matrices {
                    let length = rows*w.rows
                    guard cursor + rows*w.columns + length <= values.count else { throw CocoaError(.fileReadCorruptFile) }
                    let x = values.baseAddress! + cursor
                    cursor += rows*w.columns
                    let matrix = (raw.baseAddress! + w.offset).assumingMemoryBound(to: Int8.self)
                    let scales = (raw.baseAddress! + w.scales).assumingMemoryBound(to: UInt16.self)
                    var output = [Float](repeating: 0, count: length)
                    for backend in maxima.indices {
                        switch backend {
                        case 0: math.linear(w, x, &output, rows)
                        case 1: kv_linear(x, matrix, scales, &output, weights.scratch,
                                          Int32(rows), Int32(w.rows), Int32(w.columns))
                        default: kv_scalar(x, matrix, scales, &output, Int32(rows), Int32(w.rows), Int32(w.columns))
                        }
                        for i in 0..<length {
                            let delta = abs(output[i] - values[cursor+i])
                            maxima[backend] = delta.isFinite ? max(delta, maxima[backend]) : .infinity
                        }
                    }
                    cursor += length
                }
                try require(cursor == values.count)
            }
        }
        let report = "matrices=\(weights.matrices.count) max_gemm=\(maxima)"
        try require(maxima.allSatisfy { $0 <= 1e-5 }, report)
        return report
    }
}
#endif
