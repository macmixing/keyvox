import Foundation
import Darwin
import CryptoKit

extension ModelDownloader {
    func validateWhisperModelFiles() -> Bool {
        // 1) GGML must exist and be non-trivially sized
        guard fileManager.fileExists(atPath: modelURL.path) else { return false }
        if let size = fileSizeBytes(at: modelURL), size < minGGMLBytes {
            return false
        }

        let coreMLZipExists = fileManager.fileExists(atPath: coreMLZipURL.path)

        if coreMLZipExists {
            // If the zip is still around, extraction likely hasn't completed.
            return false
        }

        return true
    }

    func validateStrictManifestModel(_ modelID: DictationModelID) -> Bool {
        let descriptor = modelLocator.descriptor(for: modelID)
        guard descriptor.manifestFilename != nil else { return false }
        guard let installRootURL = modelLocator.resolvedInstallRootURL(for: modelID) else {
            return false
        }

        for artifact in modelLocator.installedArtifacts(for: modelID) {
            let artifactURL = modelLocator.installedArtifactURL(for: modelID, relativePath: artifact.relativePath)
            guard fileManager.fileExists(atPath: artifactURL.path) else {
                return false
            }

            let artifactDirectoryURL = artifactURL
                .deletingLastPathComponent()
                .standardizedFileURL
                .resolvingSymlinksInPath()
            let standardizedInstallRootURL = installRootURL
                .standardizedFileURL
                .resolvingSymlinksInPath()

            let installRootComponents = standardizedInstallRootURL.pathComponents
            let artifactDirectoryComponents = artifactDirectoryURL.pathComponents
            guard installRootComponents.count <= artifactDirectoryComponents.count else {
                return false
            }

            if zip(installRootComponents, artifactDirectoryComponents).contains(where: { $0 != $1 }) {
                return false
            }
        }

        return true
    }

    /// True when a working install predates the current catalog artifacts and can be
    /// replaced without interrupting dictation until the new install is ready.
    func requiresArtifactUpdate(for modelID: DictationModelID) -> Bool {
        switch modelID {
        case .parakeetTdtV3:
            return isModelReady(for: modelID) && modelLocator.isLegacyParakeetInstall()
        case .whisperBase:
            return false
        }
    }

    func sha256Hex(forFileAt url: URL) throws -> String {
        let digest = SHA256.hash(data: try Data(contentsOf: url, options: .mappedIfSafe))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func writeInstallManifest(
        _ manifest: DictationModelInstallManifest,
        to url: URL
    ) throws {
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: url, options: .atomic)
    }

    private func fileSizeBytes(at url: URL) -> Int64? {
        (try? fileManager.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? nil
    }

    nonisolated static func defaultFreeSpaceProvider(at url: URL) -> Int64? {
        let keys: Set<URLResourceKey> = [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]
        guard let resourceValues = try? url.resourceValues(forKeys: keys) else {
            return nil
        }
        // The important-usage capacity reads zero on volumes other than the startup data volume.
        return [
            resourceValues.volumeAvailableCapacityForImportantUsage,
            resourceValues.volumeAvailableCapacity.map(Int64.init)
        ].compactMap { $0 }.max()
    }

    nonisolated static func insufficientDiskSpaceMessage(requiredBytes: Int64, availableBytes: Int64) -> String {
        let shortfall = max(requiredBytes - availableBytes, 0)
        let required = AppTypography.fontSupportedSpacing(ByteCountFormatter.string(fromByteCount: requiredBytes, countStyle: .file))
        let available = AppTypography.fontSupportedSpacing(ByteCountFormatter.string(fromByteCount: availableBytes, countStyle: .file))
        let needed = AppTypography.fontSupportedSpacing(ByteCountFormatter.string(fromByteCount: shortfall, countStyle: .file))
        return String(localized: "Not enough free disk space to install the model (\(available) available, \(required) required). Free at least \(needed) and retry.", comment: "Error shown in Settings when there is not enough disk space to download a dictation or Vibes model. Vibes is a brand name and stays in English. The first %@ is the free space, the second %@ is the space required, and the third %@ is the extra space needed; each is a formatted file size.")
    }

    nonisolated static func userFacingErrorMessage(for error: Error) -> String {
        if isOutOfSpaceError(error) {
            return String(localized: "Model download failed due to low disk space. Free space and try again.", comment: "Error shown in Settings when a dictation model download fails because the disk is full.")
        }
        return String(localized: "Model download failed. Check your network/storage and retry.", comment: "Error shown in Settings when a dictation model download fails.")
    }

    nonisolated static func isOutOfSpaceError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileWriteOutOfSpaceError {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(ENOSPC) {
            return true
        }
        if nsError.domain == NSURLErrorDomain {
            let urlErrors = [
                URLError.cannotCreateFile.rawValue,
                URLError.cannotWriteToFile.rawValue
            ]
            if urlErrors.contains(nsError.code) {
                return true
            }
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isOutOfSpaceError(underlying)
        }
        return false
    }
}
