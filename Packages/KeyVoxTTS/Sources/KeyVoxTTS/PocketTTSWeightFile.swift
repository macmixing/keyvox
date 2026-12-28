import Foundation

/// The weights of one compiled Core ML model, read in place. The file is mapped read-only, so its
/// pages are never written back and the system can drop and reread them.
final class PocketTTSWeightFile: @unchecked Sendable {
    /// The header in front of each weight in a Core ML weight file.
    private enum BlobHeader {
        static let sentinel: UInt32 = 0xDEAD_BEEF
        static let float32DataType: UInt32 = 2
        static let dataTypeOffset = 4
        static let byteCountOffset = 8
        static let dataOffsetOffset = 16
        static let byteCount = 64
    }

    private let mappedFile: NSData
    private let headerOffsetsByName: [String: Int]
    private let scalarsByName: [String: Float]

    init(modelURL: URL) throws {
        let weightsURL = modelURL.appendingPathComponent("weights/weight.bin", isDirectory: false)
        mappedFile = try NSData(contentsOf: weightsURL, options: .alwaysMapped)
        let program = try String(
            contentsOf: modelURL.appendingPathComponent("model.mil", isDirectory: false),
            encoding: .utf8
        )
        (headerOffsetsByName, scalarsByName) = Self.constants(in: program)
    }

    /// The named single value the program states itself instead of keeping it in the weight file.
    func scalar(named name: String) throws -> Float {
        guard let value = scalarsByName[name] else { throw Self.invalidWeight(name) }
        return value
    }

    /// The named weight's values, valid as long as this object lives.
    func values(named name: String, count: Int) throws -> UnsafePointer<Float> {
        guard let headerOffset = headerOffsetsByName[name],
              headerOffset >= 0,
              headerOffset + BlobHeader.byteCount <= mappedFile.length else {
            throw Self.invalidWeight(name)
        }
        let header = UnsafeRawBufferPointer(start: mappedFile.bytes + headerOffset, count: BlobHeader.byteCount)
        let byteCount = count * MemoryLayout<Float>.stride
        let dataOffset = header.loadUnaligned(fromByteOffset: BlobHeader.dataOffsetOffset, as: UInt64.self)
        guard header.loadUnaligned(as: UInt32.self) == BlobHeader.sentinel,
              header.loadUnaligned(fromByteOffset: BlobHeader.dataTypeOffset, as: UInt32.self) == BlobHeader.float32DataType,
              header.loadUnaligned(fromByteOffset: BlobHeader.byteCountOffset, as: UInt64.self) == UInt64(byteCount),
              dataOffset % UInt64(MemoryLayout<Float>.alignment) == 0,
              dataOffset <= UInt64(mappedFile.length),
              UInt64(byteCount) <= UInt64(mappedFile.length) - dataOffset else {
            throw Self.invalidWeight(name)
        }
        return (mappedFile.bytes + Int(dataOffset)).assumingMemoryBound(to: Float.self)
    }

    /// The program's constants: the header offset of each one in the weight file, and the value of
    /// each one-element one it states itself.
    private static func constants(in program: String) -> (headerOffsets: [String: Int], scalars: [String: Float]) {
        var headerOffsets: [String: Int] = [:]
        var scalars: [String: Float] = [:]
        for line in program.split(separator: "\n") {
            guard let declaration = line.range(of: " = const()"),
                  let name = line[..<declaration.lowerBound].split(separator: " ").last,
                  let value = line.range(of: "val = tensor<", range: declaration.upperBound..<line.endIndex) else {
                continue
            }
            if let label = line.range(of: "offset = tensor<uint64, []>(", range: value.upperBound..<line.endIndex) {
                headerOffsets[String(name)] = Int(line[label.upperBound...].prefix(while: \.isNumber))
            } else if let label = line.range(of: "fp32, [1]>([", range: value.lowerBound..<line.endIndex) {
                scalars[String(name)] = Float(line[label.upperBound...].prefix { $0 != "]" })
            }
        }
        return (headerOffsets, scalars)
    }

    private static func invalidWeight(_ name: String) -> KeyVoxTTSError {
        .invalidAssetData(String(format: NSLocalizedString("PocketTTS asset %@ has an unexpected size.", bundle: .module, comment: "Error shown when reading copied text aloud fails: a speech engine file is damaged. %@ is a file name and stays as written. PocketTTS and Mimi are technical engine names and stay in English."), name))
    }
}
