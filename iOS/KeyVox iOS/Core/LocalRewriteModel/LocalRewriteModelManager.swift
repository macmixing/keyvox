import Combine
import CryptoKit
import Foundation
import KeyVoxVibesAdapters

@MainActor
final class LocalRewriteModelManager: ObservableObject {
    @Published private(set) var installState: LocalRewriteModelInstallState = .notInstalled
    @Published private(set) var errorMessage: String?

    let fileManager: FileManager
    let descriptor: LocalRewriteModelDescriptor
    let freeSpaceProvider: ModelManager.FreeSpaceProvider
    let backgroundDownloadCoordinator: LocalRewriteBackgroundDownloadCoordinator
    var installTask: Task<Void, Never>?
    var activationRecoveryTask: Task<Void, Never>?
    var onDidInvalidateInstalledModel: (() -> Void)?
    var appIsActive = false
    var isFinalizationInFlight = false

    init(
        fileManager: FileManager = .default,
        descriptor: LocalRewriteModelDescriptor? = nil,
        freeSpaceProvider: @escaping ModelManager.FreeSpaceProvider = ModelManager.defaultFreeSpaceProvider(at:),
        backgroundDownloadCoordinator: LocalRewriteBackgroundDownloadCoordinator
    ) {
        self.fileManager = fileManager
        self.descriptor = descriptor ?? LocalRewriteModelCatalog.descriptor
        self.freeSpaceProvider = freeSpaceProvider
        self.backgroundDownloadCoordinator = backgroundDownloadCoordinator
        self.backgroundDownloadCoordinator.stateDidChange = { [weak self] job in
            Task { @MainActor [weak self] in
                await self?.handleBackgroundDownloadStateChanged(job)
            }
        }
        refreshStatus()
    }

    func refreshStatus() {
        if let job = backgroundDownloadCoordinator.loadJob() {
            applyBackgroundJobState(job)
            return
        }
        installState = isModelReady() ? .ready : .notInstalled
        errorMessage = nil
    }

    func installedModelURL() -> URL? {
        installedModelLocator.installedModelURL()
    }

    func polishedLoRAURL() -> URL? {
        installedModelLocator.adapterURL(for: .polished)
    }

    func casualLoRAURL() -> URL? {
        installedModelLocator.adapterURL(for: .casual)
    }

    func isModelReady() -> Bool {
        installedModelLocator.isModelReady()
    }

    private var installedModelLocator: InstalledLocalRewriteModelLocator {
        InstalledLocalRewriteModelLocator(
            fileManager: fileManager,
            descriptor: descriptor,
            rootURL: finalRootURL()
        )
    }

    func finalRootURL() -> URL? {
        SharedPaths.localRewriteModelDirectoryURL(fileManager: fileManager)
    }

    func stagingRootURL() -> URL? {
        SharedPaths.localRewriteModelStagingDirectoryURL(fileManager: fileManager)
    }

    func finalArtifactURL() -> URL? {
        finalRootURL()?.appendingPathComponent(descriptor.artifact.filename, isDirectory: false)
    }

    func stagingArtifactURL() -> URL? {
        stagingRootURL()?.appendingPathComponent(descriptor.artifact.filename, isDirectory: false)
    }

    func manifestURL() -> URL? {
        finalRootURL()?.appendingPathComponent(LocalRewriteModelCatalog.manifestFilename, isDirectory: false)
    }

    func setState(_ state: LocalRewriteModelInstallState) {
        installState = state
        if case .failed(let message) = state {
            errorMessage = message
        } else {
            errorMessage = nil
        }
    }

    func setFailure(_ message: String) {
        setState(.failed(message: message))
    }

    func prepareCleanDirectory(_ url: URL) throws {
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func ensureEnoughDiskSpace(forDownloadInto stagingRootURL: URL) throws {
        try fileManager.createDirectory(at: stagingRootURL, withIntermediateDirectories: true)
        guard let freeBytes = freeSpaceProvider(stagingRootURL) else { return }

        // A fresh download clears staging first, so space held by an earlier staged artifact is available to it.
        let stagedBytes = stagingArtifactURL().flatMap { try? fileSize(at: $0) } ?? 0
        let availableBytes = freeBytes + stagedBytes
        let requiredBytes = descriptor.artifact.progressTotalBytes
        guard availableBytes >= requiredBytes else {
            throw ModelInstallError.insufficientDiskSpace(
                requiredBytes: requiredBytes,
                availableBytes: availableBytes
            )
        }
    }

    func writeManifest(_ manifest: LocalRewriteModelInstallManifest, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)
        try data.write(to: url, options: .atomic)
    }

    func readManifest(from url: URL) throws -> LocalRewriteModelInstallManifest {
        try installedModelLocator.readManifest(from: url)
    }

    func sha256Hex(forFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let data = handle.readData(ofLength: 1_048_576)
            if data.isEmpty {
                return false
            }
            hasher.update(data: data)
            return true
        }) {}

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func fileSize(at url: URL) throws -> Int64 {
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        return (attributes[.size] as? NSNumber)?.int64Value ?? 0
    }

    nonisolated static func userFacingErrorMessage(for error: Error) -> String {
        if let installError = error as? LocalRewriteModelInstallError {
            return installError.localizedDescription
        }
        return String(localized: "Vibes model download failed. Check your network/storage and retry.", comment: "Error shown when the Vibes AI model download fails. Vibes is a brand name and stays in English.")
    }

}

enum LocalRewriteModelInstallError: LocalizedError {
    case appGroupUnavailable
    case integrityCheckFailed

    var errorDescription: String? {
        switch self {
        case .appGroupUnavailable:
            return String(localized: "App Group container unavailable.", comment: "Error shown when the app's shared storage cannot be reached during a model install.")
        case .integrityCheckFailed:
            return String(localized: "Downloaded Vibes model did not match the expected SHA-256.", comment: "Error shown when the downloaded Vibes AI model fails its integrity check. Vibes is a brand name and stays in English; SHA-256 is a technical term and stays as written.")
        }
    }
}
