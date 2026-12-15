import Foundation
import CTextTaggerMath
import KeyVoxCore

struct TextTaggerConfiguration: Decodable {
    struct Thresholds: Decodable {
        /// Per engine, the scores a chunk join's sentence break must exceed before it is removed.
        /// Engines without values never join.
        let join: [String: JoinCutoffs]
        let lowercase: Float
    }

    struct JoinCutoffs: Decodable {
        /// For a chunk join in a dictation without seam re-decodes.
        let tagger: Float
        /// For a chunk join whose re-decode joined the sentences. One the re-decode did not join never joins.
        let redecode: Float

        func cutoff(redecodeJoins: Bool?) -> Float? {
            switch redecodeJoins {
            case nil: tagger
            case true?: redecode
            case false?: nil
            }
        }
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
        guard config.schema == 6, let values = config.thresholds[TextTaggerLanguage.english.rawValue],
              values.join.keys.allSatisfy({ DictationTranscriptionEngine(rawValue: $0) != nil }),
              (values.join.values.flatMap { [$0.tagger, $0.redecode] } + [values.lowercase])
                .allSatisfy({ (0...1).contains($0) })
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
