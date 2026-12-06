import Foundation

/// One file of the PocketTTS model repository: its path in the repository, its SHA-256 value, and
/// its size in bytes.
public struct PocketTTSModelFile: Equatable, Sendable {
    public let path: String
    public let sha256: String
    public let byteCount: Int64

    public init(path: String, sha256: String, byteCount: Int64) {
        self.path = path
        self.sha256 = sha256
        self.byteCount = byteCount
    }
}
