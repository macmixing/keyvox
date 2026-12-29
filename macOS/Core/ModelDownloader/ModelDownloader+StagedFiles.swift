import Foundation

/// What an interrupted download leaves in staging for the next attempt.
extension ModelDownloader {
    func resumableFile(for artifact: DictationModelArtifact, modelID: DictationModelID) -> ResumableFile {
        ResumableFile(
            remoteURL: artifact.remoteURL,
            destinationURL: modelLocator.stagedArtifactURL(for: modelID, relativePath: artifact.relativePath),
            expectedSHA256: artifact.expectedSHA256
        )
    }

    /// Staged bytes already take up their share of the space the install needs.
    func remainingRequiredBytes(for descriptor: DictationModelDescriptor) -> Int64 {
        let stagedBytes = descriptor.artifacts.reduce(Int64(0)) { bytes, artifact in
            let file = resumableFile(for: artifact, modelID: descriptor.id)
            return bytes + (fileSizeBytes(at: file.destinationURL) ?? fileSizeBytes(at: file.partialURL) ?? 0)
        }
        return max(descriptor.requiredDownloadBytes - stagedBytes, 0)
    }

    /// Staged files only serve the launch that downloaded them, so an abandoned download
    /// frees its space and a changed catalog never meets files from an older one.
    func discardInterruptedDownloads() {
        for modelID in DictationModelID.allCases {
            try? fileManager.removeItem(at: modelLocator.stagingRootURL(for: modelID))
        }
    }
}
