import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
@Suite(.serialized)
struct PocketTTSModelManagerRetryTests {
    enum Retry: CaseIterable {
        case sharedModel, sharedModelWithVoice, voice
    }

    enum Damage: CaseIterable {
        case failedInstall, changedCatalog
    }

    private static let voice = AppSettingsStore.TTSVoice.userFacingCases[0]
    private static let installedVoice = AppSettingsStore.TTSVoice.userFacingCases[1]

    @Test(arguments: Retry.allCases)
    func retryContinuesAnUnfinishedDownload(_ retry: Retry) async throws {
        let harness = try await Harness(installedVoice: Self.installedVoice)
        defer { harness.cleanup() }
        let failedJob = try harness.storeFailedJob(for: target(of: retry), unfinished: true)

        await press(retry, in: harness)

        let storedJob = try #require(harness.store.load())
        #expect(storedJob.id == failedJob.id)
        #expect(storedJob.finalizationState == .awaitingDownloads)
        #expect(storedJob.queuedVoiceAfterSharedModel == queuedVoice(of: retry))
        #expect(harness.stagedPaths(of: failedJob) == harness.downloadedPaths(of: failedJob))
        #expect(harness.installedVoiceExists)
    }

    @Test(arguments: Retry.allCases, Damage.allCases)
    func retryOfADamagedInstallStartsFromScratch(_ retry: Retry, _ damage: Damage) async throws {
        let harness = try await Harness(installedVoice: Self.installedVoice)
        defer { harness.cleanup() }
        let failedJob = try harness.storeFailedJob(
            for: target(of: retry),
            unfinished: damage != .failedInstall,
            fromChangedCatalog: damage == .changedCatalog
        )

        await press(retry, in: harness)

        let storedJob = try #require(harness.store.load())
        #expect(storedJob.id != failedJob.id)
        #expect(storedJob.canContinue(for: PocketTTSModelCatalog.descriptor(for: storedJob.target)))
        #expect(storedJob.queuedVoiceAfterSharedModel == queuedVoice(of: retry))
        #expect(harness.stagedPaths(of: failedJob).isEmpty)
        #expect(harness.installedVoiceExists)
    }

    @Test(arguments: [true, false])
    func damagedDownloadIsReplacedOnlyWhenItsJobAsksForIt(redownloadsWhenDamaged: Bool) async throws {
        let harness = try await Harness(installedVoice: Self.installedVoice)
        defer { harness.cleanup() }
        let damagedJob = try harness.storeDownloadedJob(
            for: .sharedModel,
            queuedVoice: Self.voice,
            redownloadsWhenDamaged: redownloadsWhenDamaged
        )
        harness.manager.appIsActive = true

        await harness.manager.resumeForegroundFinalizationIfNeeded()
        await harness.manager.installTask?.value

        let storedJob = try #require(harness.store.load())
        #expect((storedJob.id != damagedJob.id) == redownloadsWhenDamaged)
        #expect((storedJob.finalizationState == .failed) != redownloadsWhenDamaged)
        #expect(storedJob.redownloadsWhenDamaged == false)
        #expect(storedJob.queuedVoiceAfterSharedModel == Self.voice)
        #expect(harness.stagedPaths(of: damagedJob).isEmpty == redownloadsWhenDamaged)
    }

    @Test(arguments: [
        (200, nil, nil), (206, nil, true), (206, false, false),
    ] as [(Int, Bool?, Bool?)])
    func onlyAContinuedFileAsksForAReplacement(statusCode: Int, before: Bool?, after: Bool?) async throws {
        let harness = try await Harness(installedVoice: Self.installedVoice)
        defer { harness.cleanup() }
        let job = PocketTTSBackgroundDownloadJob(
            target: .voice(Self.voice),
            descriptor: PocketTTSModelCatalog.voiceDescriptor(for: Self.voice),
            redownloadsWhenDamaged: before
        )
        let artifact = try #require(job.artifacts.first)
        try harness.store.save(job)
        let downloadedFileURL = harness.rootURL.appendingPathComponent("download.tmp")
        try Data([1]).write(to: downloadedFileURL)

        harness.coordinator.resumableDownloadTransport(
            harness.coordinator.transport,
            didFinishDownloading: ResumableDownloadTaskDescriptor(jobID: job.id, artifactID: artifact.relativePath),
            to: downloadedFileURL,
            response: HTTPURLResponse(
                url: artifact.remoteURL,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: nil
            )
        )

        let storedJob = try #require(harness.store.load())
        #expect(storedJob.isReadyForFinalization)
        #expect(storedJob.redownloadsWhenDamaged == after)
    }

    private func target(of retry: Retry) -> PocketTTSInstallTarget {
        retry == .voice ? .voice(Self.voice) : .sharedModel
    }

    private func queuedVoice(of retry: Retry) -> AppSettingsStore.TTSVoice? {
        retry == .sharedModelWithVoice ? Self.voice : nil
    }

    private func press(_ retry: Retry, in harness: Harness) async {
        switch retry {
        case .sharedModel:
            harness.manager.repairSharedModelIfNeeded()
        case .sharedModelWithVoice:
            harness.manager.repairVoiceEnsuringSharedModel(Self.voice)
        case .voice:
            harness.manager.repairVoiceIfNeeded(Self.voice)
        }
        await harness.manager.installTask?.value
    }
}

@MainActor
private final class Harness {
    let rootURL: URL
    let store: PocketTTSBackgroundDownloadJobStore
    let coordinator: PocketTTSBackgroundDownloadCoordinator
    let manager: PocketTTSModelManager
    private let fileManager: FileManager
    private let installedVoiceFileURL: URL

    var installedVoiceExists: Bool {
        fileManager.fileExists(atPath: installedVoiceFileURL.path)
    }

    /// Makes the coordinator active first, so that its downloads use the session the blocking protocol answers.
    init(installedVoice: AppSettingsStore.TTSVoice) async throws {
        URLProtocol.registerClass(BlockingDownloadURLProtocol.self)
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fileManager = StubContainerFileManager(containerURL: rootURL)
        self.rootURL = rootURL
        self.fileManager = fileManager
        store = PocketTTSBackgroundDownloadJobStore(
            fileManager: fileManager,
            jobURLProvider: { SharedPaths.pocketTTSDownloadJobURL(fileManager: fileManager) }
        )
        coordinator = PocketTTSBackgroundDownloadCoordinator(
            fileManager: fileManager,
            jobStore: store,
            stagingRootProvider: { try PocketTTSModelManager.makeStagingRootURL(fileManager: fileManager, target: $0) }
        )
        installedVoiceFileURL = try PocketTTSModelManager.finalVoiceRootURL(installedVoice, fileManager: fileManager)
            .appendingPathComponent("audio_prompt.bin")
        try Self.write(Data([1]), to: installedVoiceFileURL)
        manager = PocketTTSModelManager(fileManager: fileManager, backgroundDownloadCoordinator: coordinator)
        await coordinator.handleAppDidBecomeActive()
    }

    /// Stores a failed job with all its files staged, except the last one when the job is `unfinished`.
    func storeFailedJob(
        for target: PocketTTSInstallTarget,
        unfinished: Bool,
        fromChangedCatalog: Bool = false
    ) throws -> PocketTTSBackgroundDownloadJob {
        var descriptor = PocketTTSModelCatalog.descriptor(for: target)
        if fromChangedCatalog {
            descriptor = PocketTTSDescriptor(
                displayName: descriptor.displayName,
                artifacts: descriptor.artifacts.map {
                    PocketTTSArtifact(
                        relativePath: $0.relativePath,
                        remoteURL: $0.remoteURL,
                        expectedSHA256: String($0.expectedSHA256.reversed()),
                        expectedByteCount: $0.expectedByteCount
                    )
                }
            )
        }
        var job = PocketTTSBackgroundDownloadJob(target: target, descriptor: descriptor)
        try stageFiles(of: &job)
        if unfinished, let missingArtifact = job.artifacts.last {
            try fileManager.removeItem(at: stagedFileURL(for: missingArtifact.relativePath, target: target))
            job.setArtifactState(.init(phase: .failed), for: missingArtifact.relativePath)
        }
        job.finalizationState = .failed
        job.lastErrorMessage = UUID().uuidString
        try store.save(job)
        manager.refreshStatus()
        return job
    }

    func storeDownloadedJob(
        for target: PocketTTSInstallTarget,
        queuedVoice: AppSettingsStore.TTSVoice,
        redownloadsWhenDamaged: Bool
    ) throws -> PocketTTSBackgroundDownloadJob {
        var job = PocketTTSBackgroundDownloadJob(
            target: target,
            descriptor: PocketTTSModelCatalog.descriptor(for: target),
            queuedVoiceAfterSharedModel: queuedVoice,
            redownloadsWhenDamaged: redownloadsWhenDamaged
        )
        try stageFiles(of: &job)
        try store.save(job)
        return job
    }

    func downloadedPaths(of job: PocketTTSBackgroundDownloadJob) -> Set<String> {
        Set(job.artifacts.map(\.relativePath).filter { job.artifactState(for: $0).phase == .downloaded })
    }

    func stagedPaths(of job: PocketTTSBackgroundDownloadJob) -> Set<String> {
        Set(job.artifacts.map(\.relativePath).filter { path in
            guard let fileURL = try? stagedFileURL(for: path, target: job.target) else { return false }
            return fileManager.fileExists(atPath: fileURL.path)
        })
    }

    func cleanup() {
        coordinator.cancelAndClearJob()
        URLProtocol.unregisterClass(BlockingDownloadURLProtocol.self)
        try? fileManager.removeItem(at: rootURL)
    }

    private func stageFiles(of job: inout PocketTTSBackgroundDownloadJob) throws {
        for artifact in job.artifacts {
            try Self.write(Data([0]), to: stagedFileURL(for: artifact.relativePath, target: job.target))
            job.setArtifactState(.init(phase: .downloaded), for: artifact.relativePath)
        }
    }

    private func stagedFileURL(
        for relativePath: String,
        target: PocketTTSInstallTarget
    ) throws -> URL {
        try coordinator.stagedArtifactURL(
            stagingRootURL: PocketTTSModelManager.makeStagingRootURL(fileManager: fileManager, target: target),
            relativePath: relativePath
        )
    }

    private static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }
}
