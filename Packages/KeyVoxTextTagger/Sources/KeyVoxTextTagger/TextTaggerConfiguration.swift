import Foundation
import CTextTaggerMath

struct TextTaggerConfiguration: Decodable {
    struct Thresholds: Decodable {
        /// The chance of being wrong a sentence period must exceed before it is removed.
        let wrongPeriod: Float
        /// The chance of being wrong a capital inside a sentence must exceed before it is lowered.
        let strayCapital: Float
    }

    let schema: Int
    let weightsSha256, tokenizerSha256: String
    let apostrophesSha256: [String: String]
    let thresholds: [String: Thresholds]

    static func read(_ directory: URL) throws -> Self {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let url = directory.appendingPathComponent("tagger_config.json")
        let config = try decoder.decode(Self.self, from: Data(contentsOf: url))
        guard config.schema == 8, let limits = config.thresholds[TextTaggerLanguage.english.rawValue],
              (0...1).contains(limits.wrongPeriod), (0...1).contains(limits.strayCapital)
        else { throw CocoaError(.fileReadCorruptFile) }
        return config
    }

    static func mapped(_ url: URL, digest: String?) throws -> Data {
        let bytes = try Data(contentsOf: url, options: .alwaysMapped)
        guard !bytes.isEmpty, let digest else { throw CocoaError(.fileReadCorruptFile) }
        var hash = [UInt8](repeating: 0, count: 32)
        bytes.withUnsafeBytes { kv_sha256($0.bindMemory(to: UInt8.self).baseAddress, $0.count, &hash) }
        guard hash.map({ String(format: "%02x", $0) }).joined() == digest else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return bytes
    }
}

extension UnsafeRawBufferPointer {
    func uint32(_ position: Int) -> Int {
        Int(UInt32(littleEndian: loadUnaligned(fromByteOffset: position, as: UInt32.self)))
    }
}
