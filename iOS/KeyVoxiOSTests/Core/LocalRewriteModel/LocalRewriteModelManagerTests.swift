import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct LocalRewriteModelManagerTests {
    @Test func insufficientDiskSpaceFailsWithoutStartingDownload() async throws {
        let harness = try Harness(freeBytes: Harness.requiredBytes - 1)
        defer { harness.cleanup() }

        harness.manager.downloadModel()
        await harness.manager.installTask?.value

        #expect(harness.manager.errorMessage == Harness.lowSpaceMessage(availableBytes: Harness.requiredBytes - 1))
        #expect(harness.jobStore.load() == nil)
    }

    @Test func insufficientDiskSpaceReplacesPreviousJobFailure() async throws {
        let harness = try Harness(freeBytes: 0)
        defer { harness.cleanup() }
        var job = LocalRewriteBackgroundDownloadJob(descriptor: Harness.descriptor)
        job.phase = .downloaded
        job.finalizationState = .failed
        try harness.jobStore.save(job)

        harness.manager.downloadModel()
        await harness.manager.installTask?.value

        let savedJob = try #require(harness.jobStore.load())
        #expect(harness.manager.errorMessage == Harness.lowSpaceMessage(availableBytes: 0))
        #expect(savedJob.id == job.id)
        #expect(savedJob.lastErrorMessage == harness.manager.errorMessage)
        #expect(savedJob.finalizationState == .failed)
        #expect(!savedJob.isReadyForFinalization)
    }

    @Test func exactOrUnknownDiskSpaceAllowsDownload() throws {
        for freeBytes in [Harness.requiredBytes, nil] {
            let harness = try Harness(freeBytes: freeBytes)
            defer { harness.cleanup() }

            #expect(throws: Never.self) {
                try harness.manager.ensureEnoughDiskSpace(forDownloadInto: harness.stagingRootURL)
            }
        }
    }

    @Test func stagedArtifactCountsAsAvailableDiskSpace() throws {
        let stagedByteCount = 100
        let harness = try Harness(freeBytes: Harness.requiredBytes - Int64(stagedByteCount))
        defer { harness.cleanup() }
        try harness.stageArtifact(byteCount: stagedByteCount)

        #expect(throws: Never.self) {
            try harness.manager.ensureEnoughDiskSpace(forDownloadInto: harness.stagingRootURL)
        }

        try harness.stageArtifact(byteCount: stagedByteCount - 1)

        #expect(throws: ModelInstallError.self) {
            try harness.manager.ensureEnoughDiskSpace(forDownloadInto: harness.stagingRootURL)
        }
    }
}

@MainActor
private struct Harness {
    static let requiredBytes: Int64 = 1_000
    static let descriptor = LocalRewriteModelDescriptor(
        id: "test-vibes-model",
        displayName: "Test Vibes Model",
        sourceRepository: "Test/Model",
        artifact: LocalRewriteModelArtifact(
            filename: "test-vibes-model.gguf",
            remoteURL: URL(string: "https://example.com/test-vibes-model.gguf")!,
            expectedSHA256: "expected",
            progressTotalBytes: requiredBytes
        )
    )

    let rootURL: URL
    let stagingRootURL: URL
    let jobStore: LocalRewriteBackgroundDownloadJobStore
    let manager: LocalRewriteModelManager

    init(freeBytes: Int64?) throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fileManager = StubContainerFileManager(containerURL: rootURL)
        let stagingRootURL = try #require(
            SharedPaths.localRewriteModelStagingDirectoryURL(fileManager: fileManager)
        )
        let jobStore = LocalRewriteBackgroundDownloadJobStore(
            fileManager: fileManager,
            jobURLProvider: { SharedPaths.localRewriteDownloadJobURL(fileManager: fileManager) }
        )
        self.rootURL = rootURL
        self.stagingRootURL = stagingRootURL
        self.jobStore = jobStore
        self.manager = LocalRewriteModelManager(
            fileManager: fileManager,
            descriptor: Self.descriptor,
            freeSpaceProvider: { _ in freeBytes },
            backgroundDownloadCoordinator: LocalRewriteBackgroundDownloadCoordinator(
                fileManager: fileManager,
                jobStore: jobStore,
                stagingArtifactURLProvider: {
                    stagingRootURL.appendingPathComponent(Self.descriptor.artifact.filename, isDirectory: false)
                }
            )
        )
    }

    static func lowSpaceMessage(availableBytes: Int64) -> String {
        ModelInstallError
            .insufficientDiskSpace(requiredBytes: requiredBytes, availableBytes: availableBytes)
            .localizedDescription
    }

    func stageArtifact(byteCount: Int) throws {
        try FileManager.default.createDirectory(at: stagingRootURL, withIntermediateDirectories: true)
        try Data(count: byteCount).write(
            to: stagingRootURL.appendingPathComponent(Self.descriptor.artifact.filename, isDirectory: false)
        )
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: rootURL)
    }
}

private final class StubContainerFileManager: FileManager, @unchecked Sendable {
    private let stubContainerURL: URL

    init(containerURL: URL) {
        stubContainerURL = containerURL
        super.init()
    }

    override func containerURL(forSecurityApplicationGroupIdentifier groupIdentifier: String) -> URL? {
        stubContainerURL
    }
}
