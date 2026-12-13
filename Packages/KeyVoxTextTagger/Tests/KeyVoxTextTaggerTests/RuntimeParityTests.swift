#if canImport(Darwin)
import Foundation
import XCTest
import KeyVoxCore
import CTextTaggerMath
@testable import KeyVoxTextTagger

final class RuntimeParityTests: XCTestCase {
    private struct Reference: Decodable {
        let text: String
        let ids: [Int]
        let logits, probabilities: [Float]
        let matches: Int
    }

    private var directory: URL {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return root.appendingPathComponent("ModelTraining/artifacts/text-tagger/runtime")
    }

    override func setUpWithError() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: directory.path),
                          "Generate the local PyTorch reference with Tools/KeyVoxTextTaggerRuntime/export.py")
    }

    func testBenchmark() throws {
        let report = try TaggerBenchmark.run(directory: directory)
        print("TAGGER \(report)")
        #if !DEBUG
        XCTAssertTrue(report.hasSuffix("passed=true"))
        #endif
    }

    func testReference() throws {
        try compare("reference.json", words: 40)
    }

    func testByteFallbackAcrossWindows() throws {
        try compare("fallback.json", words: 1)
    }

    func testReferenceAcrossPoolingBatches() throws {
        try compare("windows.json", words: 240)
    }

    private func compare(_ filename: String, words: Int) throws {
        let model = try DictationTextTagger(directory: directory)
        let fixture = try JSONDecoder().decode(Reference.self, from: Data(
            contentsOf: directory.appendingPathComponent(filename)))
        let input = DictationTextTaggerInput(text: fixture.text, localeContext: .init(asrLanguageCode: "en"))
        let spans = WordSpanTokenizer(input, resolver: model.resolver)
        XCTAssertEqual(spans.words.count, words)
        if words > model.weights.stride || words == 1 {
            XCTAssertGreaterThan(fixture.ids.count, model.weights.context)
        } else {
            XCTAssertEqual(fixture.ids.count, 60)
        }
        XCTAssertEqual(model.tokenizer.encode(input.text, words: spans.words.map(\.range)).ids, fixture.ids)
        var matches = 0
        model.resolver.matches(spans) { _, _, _ in matches += 1 }
        XCTAssertEqual(matches, fixture.matches)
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
        print("TAGGER logits=\(logits.count) max_logit=\(logit) max_probability=\(probability)")
        XCTAssertLessThanOrEqual(logit, 1e-3)
        XCTAssertLessThanOrEqual(probability, 5e-4)
    }

    func testBufferedSearchPreservesPhraseAcrossHandoff() throws {
        let resolver = try DictationTextTagger(directory: directory).resolver
        let sample = try JSONDecoder().decode(Reference.self, from: Data(
            contentsOf: directory.appendingPathComponent("reference.json")))
        let input = DictationTextTaggerInput(text: sample.text, localeContext: .init(asrLanguageCode: "en"))
        let spans = WordSpanTokenizer(input, resolver: resolver)
        var ranges = [Range<Int>](), alternatives = [[String]]()
        resolver.matches(spans) { range, _, choices in
            ranges.append(range)
            alternatives.append(choices)
        }
        let phrase = try XCTUnwrap(ranges.first { $0.count > 1 })
        var actual = [Range<Int>](), choices = [[String]]()
        let boundary = phrase.lowerBound + 1
        for starts in [0..<boundary, boundary..<spans.words.count] {
            let search = CandidateSearch(resolver: resolver, input: spans, starts: starts)
            search.visit { range, _, row in
                actual.append(range)
                choices.append(row)
            }
        }
        XCTAssertEqual(actual, ranges)
        XCTAssertEqual(choices, alternatives)
    }

    func testAttentionProducts() throws {
        let weights = try DictationTextTagger(directory: directory).weights
        let data = try Data(contentsOf: directory.appendingPathComponent("attention.f32"))
        let n = 60, d = weights.width, head = d/weights.heads
        let length = n * (3*d + n + head)
        XCTAssertEqual(data.count, length * MemoryLayout<Float>.stride)
        guard data.count == length * MemoryLayout<Float>.stride else { return }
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
        print("TAGGER attention=\(maxScore),\(maxMix)")
        XCTAssertLessThanOrEqual(maxScore, 1e-5)
        XCTAssertLessThanOrEqual(maxMix, 1e-5)
    }

    func testEveryProjection() throws {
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
                XCTAssertEqual(cursor, values.count)
            }
        }
        print("TAGGER matrices=\(weights.matrices.count) max_gemm=\(maxima)")
        for error in maxima { XCTAssertLessThanOrEqual(error, 1e-5) }
    }

    func testDecodedSpellingsAndRankOrderMatchEntireTrainingTable() throws {
        let index = try DictationTextTagger(directory: directory).resolver.index
        let expected = try String(contentsOf: directory.appendingPathComponent("records.sha256"), encoding: .utf8)
        var block = Data()
        try index.enumerate { _, key, row in
            block.append(contentsOf: key)
            block.append(0)
            block.append(UInt8(row.count))
            for id in row {
                withUnsafeBytes(of: UInt32(id).littleEndian) { block.append(contentsOf: $0) }
            }
        }
        var digest = [UInt8](repeating: 0, count: 32)
        block.withUnsafeBytes { kv_sha256($0.bindMemory(to: UInt8.self).baseAddress, $0.count, &digest) }
        XCTAssertEqual(digest.map { String(format: "%02x", $0) }.joined(), expected)
    }

    func testIncorrectTableHashDisablesTagging() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.copyItem(at: directory, to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let table = url.appendingPathComponent("sound-alike-groups-en.kvs")
        var data = try Data(contentsOf: table)
        data[data.count-1] ^= 1
        try data.write(to: table)
        XCTAssertTrue(DictationTextTagger.load(directory: url) is NoOpDictationTextTagger)
    }
}
#endif
