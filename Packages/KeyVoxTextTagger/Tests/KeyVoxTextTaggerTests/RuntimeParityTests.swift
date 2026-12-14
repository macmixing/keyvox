#if canImport(Darwin)
import Foundation
import XCTest
import KeyVoxCore
import CTextTaggerMath
@testable import KeyVoxTextTagger

final class RuntimeParityTests: XCTestCase {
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

    func testReferenceParity() throws {
        print("TAGGER \(try ParityProbe(directory: directory).run())")
    }

    func testBufferedSearchPreservesPhraseAcrossHandoff() throws {
        let resolver = try DictationTextTagger(directory: directory).resolver
        struct Sample: Decodable { let text: String }
        let sample = try JSONDecoder().decode(Sample.self, from: Data(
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
