#if canImport(Darwin)
import Foundation
import XCTest
import KeyVoxCore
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

    func testIncorrectApostropheListHashDisablesTagging() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.copyItem(at: directory, to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let list = url.appendingPathComponent("apostrophes-en.txt")
        var data = try Data(contentsOf: list)
        data[data.count-1] ^= 1
        try data.write(to: list)
        XCTAssertTrue(DictationTextTagger.load(directory: url) is NoOpDictationTextTagger)
    }
}
#endif
