import Combine
import CryptoKit
import Foundation
import KeyVoxVibesAdapters

@MainActor
final class MacLocalRewriteModelManager: ObservableObject {
    private static let downloadProgressPublishInterval: Duration = .milliseconds(50)

    typealias DownloadClosure = @Sendable (
        URL,
        @escaping @Sendable (MacLocalRewriteModelDownloadProgressSnapshot) -> Void
    ) async throws -> URL

    @Published private(set) var installState: MacLocalRewriteModelInstallState = .notInstalled
    @Published private(set) var errorMessage: String?

    let fileManager: FileManager
    let appSupportRootURL: URL
    let descriptor: MacLocalRewriteModelDescriptor
    let freeSpaceProvider: ModelDownloader.FreeSpaceProvider
    let download: DownloadClosure
    var installTask: Task<Void, Never>?
    var onWillDownloadModel: (() -> Void)?
    var onDidInvalidateInstalledModel: (() -> Void)?
    private var pendingDownloadProgress: Double?
    private var downloadProgressPublishTask: Task<Void, Never>?

    init(
        fileManager: FileManager = .default,
        appSupportRootURL: URL? = nil,
        descriptor: MacLocalRewriteModelDescriptor? = nil,
        freeSpaceProvider: @escaping ModelDownloader.FreeSpaceProvider = ModelDownloader.defaultFreeSpaceProvider(at:),
        download: DownloadClosure? = nil,
        refreshOnInit: Bool = true
    ) {
        self.fileManager = fileManager
        self.appSupportRootURL = appSupportRootURL ?? Self.defaultAppSupportRootURL(fileManager: fileManager)
        self.descriptor = descriptor ?? MacLocalRewriteModelCatalog.descriptor
        self.freeSpaceProvider = freeSpaceProvider
        self.download = download ?? Self.resumableDownload(
            of: Self.resumableFile(appSupportRootURL: self.appSupportRootURL, descriptor: self.descriptor)
        )
        // An interrupted download only serves the launch that started it, so an abandoned one
        // frees its space and a changed model never meets bytes from an older one.
        try? fileManager.removeItem(at: stagingRootURL())

        if refreshOnInit {
            refreshStatus()
        }
    }

    func refreshStatus() {
        guard installTask == nil else { return }
        installState = isModelReady() ? .ready : .notInstalled
        errorMessage = nil
    }

    func installedModelURL() -> URL? {
        guard isModelReady() else { return nil }
        return finalArtifactURL()
    }

    func polishedLoRAURL() -> URL? {
        if let bundledAdapterURL = KeyVoxVibesAdapterCatalog.url(for: .polished) {
            return bundledAdapterURL
        }

        return installedLoRAURL(filename: MacLocalRewriteModelCatalog.polishedLoRAFilename)
    }

    func casualLoRAURL() -> URL? {
        if let bundledAdapterURL = KeyVoxVibesAdapterCatalog.url(for: .casual) {
            return bundledAdapterURL
        }

        return installedLoRAURL(filename: MacLocalRewriteModelCatalog.casualLoRAFilename)
    }

    func isModelReady() -> Bool {
        guard let manifest = try? readManifest(from: manifestURL()),
              fileManager.fileExists(atPath: manifestURL().path),
              fileManager.fileExists(atPath: finalArtifactURL().path) else {
            return false
        }

        return manifest.modelID == descriptor.id
            && manifest.artifactFilename == descriptor.artifact.filename
            && manifest.expectedSHA256.lowercased() == descriptor.artifact.expectedSHA256.lowercased()
            && manifest.installedSHA256.lowercased() == descriptor.artifact.expectedSHA256.lowercased()
    }

    func downloadModel() {
        guard installTask == nil else { return }
        onWillDownloadModel?()
        installTask = Task { [weak self] in
            await self?.performDownloadModel()
        }
    }

    func deleteModel() {
        onDidInvalidateInstalledModel?()
        installTask?.cancel()
        installTask = nil
        resetDownloadProgressPublishing()
        try? fileManager.removeItem(at: finalRootURL())
        try? fileManager.removeItem(at: stagingRootURL())
        refreshStatus()
    }

    private func installedLoRAURL(filename: String) -> URL? {
        guard isModelReady() else { return nil }
        let adapterURL = finalRootURL().appendingPathComponent(filename, isDirectory: false)
        return fileManager.fileExists(atPath: adapterURL.path) ? adapterURL : nil
    }

    private func performDownloadModel() async {
        defer {
            if !Task.isCancelled {
                resetDownloadProgressPublishing()
                installTask = nil
            }
        }

        do {
            try Task.checkCancellation()
            resetDownloadProgressPublishing()
            setState(.downloading(progress: 0))
            try fileManager.createDirectory(at: stagingRootURL(), withIntermediateDirectories: true)
            try ensureEnoughDiskSpace()

            let temporaryURL = try await download(descriptor.artifact.remoteURL) { [weak self] snapshot in
                Task { @MainActor [weak self] in
                    guard let self, self.canPublishDownloadProgress else { return }
                    let progress = Self.progressFraction(
                        snapshot: snapshot,
                        fallbackExpectedBytes: self.descriptor.artifact.progressTotalBytes
                    )
                    self.publishDownloadProgress(progress)
                }
            }

            try Task.checkCancellation()

            flushDownloadProgress()
            setState(.installing(progress: 0.93))
            try fileManager.createDirectory(
                at: stagingArtifactURL().deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try replaceItem(at: stagingArtifactURL(), with: temporaryURL)

            setState(.installing(progress: 0.96))
            let installedHash = try sha256Hex(forFileAt: stagingArtifactURL())
            guard installedHash.lowercased() == descriptor.artifact.expectedSHA256.lowercased() else {
                throw MacLocalRewriteModelInstallError.integrityCheckFailed
            }

            setState(.installing(progress: 0.98))
            try prepareCleanDirectory(finalRootURL())
            try fileManager.moveItem(at: stagingArtifactURL(), to: finalArtifactURL())

            let manifest = MacLocalRewriteModelInstallManifest(
                modelID: descriptor.id,
                artifactFilename: descriptor.artifact.filename,
                sourceRepository: descriptor.sourceRepository,
                expectedSHA256: descriptor.artifact.expectedSHA256,
                installedSHA256: installedHash,
                fileSize: try fileSize(at: finalArtifactURL()),
                installedAt: Date()
            )
            try writeManifest(manifest, to: manifestURL())
            try? fileManager.removeItem(at: stagingRootURL())
            setState(.ready)
        } catch where Task.isCancelled {
            // Deleting the model cancelled this attempt and cleared its files.
            // The staging folder and the state may already belong to a newer one.
        } catch is CancellationError {
            try? fileManager.removeItem(at: stagingRootURL())
            setFailure(MacLocalRewriteModelManagerCopy.downloadCancelled)
        } catch {
            // Only an interrupted download leaves something the next attempt can continue.
            if case .installing = installState {
                try? fileManager.removeItem(at: stagingRootURL())
            }
            setFailure(Self.userFacingErrorMessage(for: error))
        }
    }

    private func ensureEnoughDiskSpace() throws {
        // Bytes kept from an interrupted download already take up their share of the space.
        let partialURL = Self.resumableFile(appSupportRootURL: appSupportRootURL, descriptor: descriptor).partialURL
        let downloadedBytes = (try? fileSize(at: partialURL)) ?? 0
        let requiredBytes = max(descriptor.artifact.progressTotalBytes - downloadedBytes, 0)
        guard let availableBytes = freeSpaceProvider(stagingRootURL()),
              availableBytes < requiredBytes else {
            return
        }
        throw MacLocalRewriteModelInstallError.insufficientDiskSpace(
            requiredBytes: requiredBytes,
            availableBytes: availableBytes
        )
    }

    private func finalRootURL() -> URL {
        appSupportRootURL
            .appendingPathComponent("Models", isDirectory: true)
            .appendingPathComponent("rewrite", isDirectory: true)
            .appendingPathComponent(descriptor.id, isDirectory: true)
    }

    private func stagingRootURL() -> URL {
        Self.stagingRootURL(appSupportRootURL: appSupportRootURL, descriptor: descriptor)
    }

    nonisolated private static func stagingRootURL(
        appSupportRootURL: URL,
        descriptor: MacLocalRewriteModelDescriptor
    ) -> URL {
        appSupportRootURL
            .appendingPathComponent("Models", isDirectory: true)
            .appendingPathComponent("rewrite", isDirectory: true)
            .appendingPathComponent(".staging", isDirectory: true)
            .appendingPathComponent(descriptor.id, isDirectory: true)
    }

    nonisolated private static func resumableFile(
        appSupportRootURL: URL,
        descriptor: MacLocalRewriteModelDescriptor
    ) -> ResumableFile {
        ResumableFile(
            remoteURL: descriptor.artifact.remoteURL,
            destinationURL: stagingRootURL(appSupportRootURL: appSupportRootURL, descriptor: descriptor)
                .appendingPathComponent("\(descriptor.artifact.filename).download", isDirectory: false),
            expectedSHA256: descriptor.artifact.expectedSHA256
        )
    }

    private func finalArtifactURL() -> URL {
        finalRootURL().appendingPathComponent(descriptor.artifact.filename, isDirectory: false)
    }

    private func stagingArtifactURL() -> URL {
        stagingRootURL().appendingPathComponent(descriptor.artifact.filename, isDirectory: false)
    }

    private func manifestURL() -> URL {
        finalRootURL().appendingPathComponent(MacLocalRewriteModelCatalog.manifestFilename, isDirectory: false)
    }

    private func setState(_ state: MacLocalRewriteModelInstallState) {
        installState = state
        if case .failed(let message) = state {
            errorMessage = message
        } else {
            errorMessage = nil
        }
    }

    private func setFailure(_ message: String) {
        setState(.failed(message: message))
    }

    private var canPublishDownloadProgress: Bool {
        if case .downloading = installState {
            return true
        }
        return false
    }

    private func publishDownloadProgress(_ progress: Double) {
        pendingDownloadProgress = min(max(progress, 0), 0.92)

        guard downloadProgressPublishTask == nil else { return }
        downloadProgressPublishTask = Task { @MainActor [weak self] in
            while let self, let progress = self.pendingDownloadProgress {
                self.pendingDownloadProgress = nil
                self.setState(.downloading(progress: progress))
                try? await Task.sleep(for: Self.downloadProgressPublishInterval)
            }

            self?.downloadProgressPublishTask = nil
        }
    }

    private func flushDownloadProgress() {
        if let pendingDownloadProgress {
            self.pendingDownloadProgress = nil
            setState(.downloading(progress: pendingDownloadProgress))
        }

        downloadProgressPublishTask?.cancel()
        downloadProgressPublishTask = nil
    }

    private func resetDownloadProgressPublishing() {
        pendingDownloadProgress = nil
        downloadProgressPublishTask?.cancel()
        downloadProgressPublishTask = nil
    }

    private func prepareCleanDirectory(_ url: URL) throws {
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
    }

    private func replaceItem(at destinationURL: URL, with sourceURL: URL) throws {
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.moveItem(at: sourceURL, to: destinationURL)
    }

    private func writeManifest(_ manifest: MacLocalRewriteModelInstallManifest, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)
        try data.write(to: url, options: .atomic)
    }

    private func readManifest(from url: URL) throws -> MacLocalRewriteModelInstallManifest {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(MacLocalRewriteModelInstallManifest.self, from: data)
    }

    private func sha256Hex(forFileAt url: URL) throws -> String {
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

    private func fileSize(at url: URL) throws -> Int64 {
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        return (attributes[.size] as? NSNumber)?.int64Value ?? 0
    }

    nonisolated private static func defaultAppSupportRootURL(fileManager: FileManager) -> URL {
        let appSupportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return appSupportURL.appendingPathComponent("KeyVox", isDirectory: true)
    }

    nonisolated private static func progressFraction(
        snapshot: MacLocalRewriteModelDownloadProgressSnapshot,
        fallbackExpectedBytes: Int64
    ) -> Double {
        let expectedBytes = max(snapshot.expectedBytes ?? fallbackExpectedBytes, fallbackExpectedBytes)
        guard expectedBytes > 0 else { return 0 }
        return Double(min(snapshot.completedBytes, expectedBytes)) / Double(expectedBytes)
    }

    private static func userFacingErrorMessage(for error: Error) -> String {
        if let installError = error as? MacLocalRewriteModelInstallError {
            return installError.localizedDescription
        }
        return MacLocalRewriteModelManagerCopy.downloadFailed
    }

    nonisolated private static func resumableDownload(of file: ResumableFile) -> DownloadClosure {
        { _, progress in
            let session = ResumableFileDownload.makeSession()
            defer { session.finishTasksAndInvalidate() }

            let download = ResumableFileDownload(file: file, session: session) { writtenBytes, totalBytes in
                progress(
                    MacLocalRewriteModelDownloadProgressSnapshot(
                        fractionCompleted: totalBytes > 0 ? Double(writtenBytes) / Double(totalBytes) : 0,
                        completedBytes: writtenBytes,
                        expectedBytes: totalBytes > 0 ? totalBytes : nil
                    )
                )
            }

            do {
                return try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { continuation in
                        download.start { continuation.resume(with: $0) }
                    }
                } onCancel: {
                    download.cancel()
                }
            } catch ResumableFileDownloadError.checksumMismatch {
                throw MacLocalRewriteModelInstallError.integrityCheckFailed
            }
        }
    }
}

enum MacLocalRewriteModelInstallError: LocalizedError {
    case insufficientDiskSpace(requiredBytes: Int64, availableBytes: Int64)
    case integrityCheckFailed

    var errorDescription: String? {
        switch self {
        case let .insufficientDiskSpace(requiredBytes, availableBytes):
            return ModelDownloader.insufficientDiskSpaceMessage(
                requiredBytes: requiredBytes,
                availableBytes: availableBytes
            )
        case .integrityCheckFailed:
            return MacLocalRewriteModelManagerCopy.integrityCheckFailed
        }
    }
}

private enum MacLocalRewriteModelManagerCopy {
    static let downloadFailed = String(localized: "Vibes model download failed. Check your network/storage and retry.", comment: "Error shown on the Vibes setup card in Settings when the Vibes model download fails. Vibes is a brand name and stays in English.")
    static let downloadCancelled = String(localized: "Vibes model download was cancelled.", comment: "Error shown on the Vibes setup card in Settings when the Vibes model download is cancelled. Vibes is a brand name and stays in English.")
    static let integrityCheckFailed = String(localized: "Downloaded Vibes model did not match the expected SHA-256.", comment: "Error shown on the Vibes setup card in Settings when the downloaded Vibes model fails its integrity check. SHA-256 is a technical name and stays as written. Vibes is a brand name and stays in English.")
}

struct MacLocalRewriteModelDownloadProgressSnapshot: Sendable {
    let fractionCompleted: Double
    let completedBytes: Int64
    let expectedBytes: Int64?

    nonisolated init(
        fractionCompleted: Double,
        completedBytes: Int64,
        expectedBytes: Int64?
    ) {
        self.fractionCompleted = fractionCompleted
        self.completedBytes = completedBytes
        self.expectedBytes = expectedBytes
    }

    nonisolated static let complete = MacLocalRewriteModelDownloadProgressSnapshot(
        fractionCompleted: 1,
        completedBytes: 1,
        expectedBytes: 1
    )
}
