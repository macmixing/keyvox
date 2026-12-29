import Foundation
import XCTest
@testable import KeyVoxTTS

final class PocketTTSWeightFileTests: XCTestCase {
    private var modelURL: URL!

    override func setUpWithError() throws {
        modelURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: modelURL.appendingPathComponent("weights", isDirectory: true),
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: modelURL)
    }

    func testReadsWeightsAndScalarsByName() throws {
        try writeModel(weights: [1.5, -2, 0.25], storedCount: 3)

        let file = try PocketTTSWeightFile(modelURL: modelURL)

        let values = try file.values(named: "layer_weight", count: 3)
        XCTAssertEqual(Array(UnsafeBufferPointer(start: values, count: 3)), [1.5, -2, 0.25])
        XCTAssertEqual(try file.scalar(named: "layer_bias"), -0.75)
    }

    /// Reading past the end of a mapped file would end the process instead of failing the request.
    func testRefusesWeightsTheFileDoesNotHold() throws {
        try writeModel(weights: [1.5, -2, 0.25], storedCount: 2)

        let file = try PocketTTSWeightFile(modelURL: modelURL)

        XCTAssertThrowsError(try file.values(named: "layer_weight", count: 3))
        XCTAssertThrowsError(try file.values(named: "layer_weight", count: 2))
        XCTAssertThrowsError(try file.values(named: "other_weight", count: 3))
    }

    /// Writes a one-weight model whose header names every weight but whose file keeps `storedCount`.
    private func writeModel(weights: [Float], storedCount: Int) throws {
        let headerOffset = 64
        let dataOffset = headerOffset + 64
        var file = Data(count: dataOffset)
        file.replaceSubrange(headerOffset..<(headerOffset + 24), with: Self.bytes(UInt32(0xDEAD_BEEF))
            + Self.bytes(UInt32(2))
            + Self.bytes(UInt64(weights.count * MemoryLayout<Float>.stride))
            + Self.bytes(UInt64(dataOffset)))
        for weight in weights.prefix(storedCount) {
            file.append(Self.bytes(weight))
        }
        try file.write(to: modelURL.appendingPathComponent("weights/weight.bin", isDirectory: false))

        let program = """
                tensor<fp32, [3]> layer_weight = const()[name = tensor<string, []>("layer_weight"), val = tensor<fp32, [3]>(BLOBFILE(path = tensor<string, []>("@model_path/weights/weight.bin"), offset = tensor<uint64, []>(\(headerOffset))))];
                tensor<fp32, [1]> layer_bias = const()[name = tensor<string, []>("layer_bias"), val = tensor<fp32, [1]>([-0.75])];
        """
        try program.write(to: modelURL.appendingPathComponent("model.mil", isDirectory: false), atomically: true, encoding: .utf8)
    }

    private static func bytes<Value>(_ value: Value) -> Data {
        withUnsafeBytes(of: value) { Data($0) }
    }
}
