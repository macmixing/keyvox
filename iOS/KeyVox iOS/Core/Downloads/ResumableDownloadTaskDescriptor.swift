import Foundation

struct ResumableDownloadTaskDescriptor: Sendable {
    nonisolated private static let separator = "::"

    let jobID: UUID
    let artifactID: String
    /// Whether the task continues an earlier one, kept with the task so it survives a relaunch.
    let isResuming: Bool

    nonisolated private static let resumingMarker = "resuming"

    /// The artifact alone, the same whether or not its task continues an earlier one.
    nonisolated var key: String {
        let encodedArtifactID = Data(artifactID.utf8).base64EncodedString()
        return jobID.uuidString + Self.separator + encodedArtifactID
    }

    nonisolated var encoded: String {
        isResuming ? key + Self.separator + Self.resumingMarker : key
    }

    nonisolated init(jobID: UUID, artifactID: String, isResuming: Bool = false) {
        self.jobID = jobID
        self.artifactID = artifactID
        self.isResuming = isResuming
    }

    nonisolated func resuming(_ isResuming: Bool) -> Self {
        Self(jobID: jobID, artifactID: artifactID, isResuming: isResuming)
    }

    nonisolated init?(encoded: String) {
        let components = encoded.components(separatedBy: Self.separator)
        guard components.count == 2 || (components.count == 3 && components[2] == Self.resumingMarker),
              let jobID = UUID(uuidString: components[0]),
              let artifactData = Data(base64Encoded: components[1]),
              let artifactID = String(data: artifactData, encoding: .utf8) else {
            return nil
        }
        self.jobID = jobID
        self.artifactID = artifactID
        self.isResuming = components.count == 3
    }
}
