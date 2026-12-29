import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
@Suite(.serialized)
struct ModelBackgroundDownloadCoordinatorTests {
    @Test func dictationUsesIndependentBackgroundSessionNamespace() {
        #expect(
            ModelBackgroundDownloadCoordinator.sessionIdentifier
                != PocketTTSBackgroundDownloadCoordinator.sessionIdentifier
        )
        #expect(
            ModelBackgroundDownloadCoordinator.sessionIdentifier
                != LocalRewriteBackgroundDownloadCoordinator.sessionIdentifier
        )
    }

    @Test func lifecycleEntryPointsSettleTransportInRequestedSessionMode() async {
        let harness = makeHarness()
        defer { harness.cleanup() }

        await harness.coordinator.handleAppDidBecomeActive()

        #expect(harness.coordinator.transport.appIsActive)
        #expect(!harness.coordinator.transport.isTransitioning)

        harness.coordinator.handleAppWillResignActive()
        await waitForLifecycleTransition(in: harness.coordinator.transport)

        #expect(!harness.coordinator.transport.appIsActive)
        #expect(!harness.coordinator.transport.isTransitioning)
    }

    @Test func synchronizationRecoversPersistedArtifactFromTaskSnapshot() async throws {
        let modelID = DictationModelID.parakeetTdtV3
        let artifact = try #require(DictationModelCatalog.descriptor(for: modelID).artifacts.first)
        let persistedCompletedBytes: Int64 = 123
        let taskIdentifier = 1
        var job = ModelBackgroundDownloadJob(modelID: modelID)
        job.setArtifactState(
            .init(
                phase: .downloading,
                completedBytes: persistedCompletedBytes,
                expectedBytes: artifact.progressTotalBytes
            ),
            for: artifact.relativePath
        )
        let jobID = job.id
        let harness = makeHarness { requestedJobID in
            guard requestedJobID == jobID else { return [:] }
            return [
                artifact.relativePath: ModelBackgroundDownloadTaskSnapshot(
                    taskIdentifier: taskIdentifier,
                    completedBytes: 0,
                    expectedBytes: artifact.progressTotalBytes
                )
            ]
        }
        defer { harness.cleanup() }
        try harness.store.save(job)

        let recoveredJob = await harness.coordinator.synchronizeWithSystemTasks()

        #expect(recoveredJob?.artifactState(for: artifact.relativePath).phase == .downloading)
        #expect(recoveredJob?.artifactState(for: artifact.relativePath).taskIdentifier == taskIdentifier)
        #expect(
            recoveredJob?.artifactState(for: artifact.relativePath).completedBytes ?? 0
                >= persistedCompletedBytes
        )
    }

    @Test func progressFollowsOnlyAnArtifactThatStartsFromItsBeginning() throws {
        let harness = makeHarness()
        defer { harness.cleanup() }
        let artifact = try #require(
            DictationModelCatalog.descriptor(for: .whisperBase).artifacts.first
        )
        var job = ModelBackgroundDownloadJob(modelID: .whisperBase)
        job.setArtifactState(
            .init(phase: .failed, completedBytes: artifact.progressTotalBytes / 2),
            for: artifact.relativePath
        )
        try harness.store.save(job)
        let descriptor = ResumableDownloadTaskDescriptor(jobID: job.id, artifactID: artifact.relativePath)
        let recordedProgress = job.downloadProgressFraction

        harness.coordinator.resumableDownloadTransport(
            harness.coordinator.transport,
            didStartFromBeginning: descriptor,
            totalBytesWritten: artifact.progressTotalBytes
        )
        #expect(harness.store.load()?.downloadProgressFraction == recordedProgress)

        harness.coordinator.resumableDownloadTransport(
            harness.coordinator.transport,
            didStartFromBeginning: descriptor,
            totalBytesWritten: 0
        )
        #expect(harness.store.load()?.downloadProgressFraction == 0)
    }

    @Test(arguments: [
        (200, nil, nil), (206, nil, true), (206, false, false),
    ] as [(Int, Bool?, Bool?)])
    func onlyAContinuedFileAsksForAReplacement(statusCode: Int, before: Bool?, after: Bool?) throws {
        let harness = makeHarness()
        defer { harness.cleanup() }
        let job = ModelBackgroundDownloadJob(modelID: .whisperBase, redownloadsWhenDamaged: before)
        let artifact = try #require(DictationModelCatalog.descriptor(for: job.modelID).artifacts.first)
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
        #expect(storedJob.artifactState(for: artifact.relativePath).isDownloaded)
        #expect(storedJob.redownloadsWhenDamaged == after)
    }

    @Test(arguments: [true, false])
    func retryKeepsAFailedDownloadAndReplacesAFailedInstall(installFailed: Bool) async throws {
        URLProtocol.registerClass(BlockingDownloadURLProtocol.self)
        defer { URLProtocol.unregisterClass(BlockingDownloadURLProtocol.self) }
        let harness = makeHarness()
        defer { harness.cleanup() }
        var failedJob = ModelBackgroundDownloadJob(modelID: .whisperBase, finalizationState: .failed)
        for artifact in DictationModelCatalog.descriptor(for: failedJob.modelID).artifacts {
            failedJob.setArtifactState(
                .init(phase: installFailed ? .downloaded : .failed),
                for: artifact.relativePath
            )
        }
        try harness.store.save(failedJob)
        await harness.coordinator.handleAppDidBecomeActive()
        try harness.store.save(failedJob)

        let retriedJob = try await harness.coordinator.startOrResumeJob(for: failedJob.modelID)

        #expect((retriedJob.id == failedJob.id) != installFailed)
        #expect(retriedJob.hasActiveDownload)
    }

    @Test func cancelJobCancelsEveryArtifactTaskInDictationNamespace() async throws {
        URLProtocol.registerClass(BlockingDownloadURLProtocol.self)
        defer { URLProtocol.unregisterClass(BlockingDownloadURLProtocol.self) }
        let harness = makeHarness()
        defer { harness.cleanup() }
        let job = ModelBackgroundDownloadJob(modelID: .whisperBase)
        try harness.store.save(job)
        let artifact = try #require(DictationModelCatalog.descriptor(for: job.modelID).artifacts.first)
        let task = harness.coordinator.transport.session(for: .foreground).downloadTask(with: artifact.remoteURL)
        task.taskDescription = ResumableDownloadTaskDescriptor(
            jobID: job.id,
            artifactID: artifact.relativePath
        ).encoded
        task.resume()
        try await waitForTask(task, in: harness.coordinator.transport)

        await harness.coordinator.cancelJob(for: job.modelID)

        #expect(task.state == .canceling || task.state == .completed)
    }

    @Test func progressBetweenStepsIsShownButNotSaved() throws {
        let harness = makeHarness(taskSnapshotProvider: { _ in [:] })
        defer { harness.cleanup() }
        let job = ModelBackgroundDownloadJob(modelID: .parakeetTdtV3)
        let artifact = try largestArtifact(for: job.modelID)
        let stepBytes = progressStepBytes(for: job)
        let savedChanges = EventCounter()
        let liveChanges = EventCounter()
        harness.coordinator.stateDidChange = { _ in savedChanges.increment() }
        harness.coordinator.liveProgressDidChange = { liveChanges.increment() }
        try harness.store.save(job)

        reportProgress(1, of: artifact, jobID: job.id, to: harness.coordinator)
        #expect(savedChanges.count == 1)
        #expect(harness.savedState(of: artifact)?.phase == .downloading)

        reportProgress(stepBytes / 2, of: artifact, jobID: job.id, to: harness.coordinator)
        #expect(savedChanges.count == 1)
        #expect(liveChanges.count == 1)
        #expect(harness.savedState(of: artifact)?.completedBytes == 1)
        #expect(harness.coordinator.loadJob()?.artifactState(for: artifact.relativePath).completedBytes == stepBytes / 2)

        reportProgress(stepBytes * 2, of: artifact, jobID: job.id, to: harness.coordinator)
        #expect(savedChanges.count == 2)
        #expect(harness.savedState(of: artifact)?.completedBytes == stepBytes * 2)
    }

    @Test func liveProgressIsExactlyTheProgressOfAJobSavedOnEveryReport() throws {
        let harness = makeHarness(taskSnapshotProvider: { _ in [:] })
        defer { harness.cleanup() }
        var expectedJob = ModelBackgroundDownloadJob(modelID: .parakeetTdtV3)
        let artifacts = DictationModelCatalog.descriptor(for: expectedJob.modelID).artifacts
        try harness.store.save(expectedJob)

        for round in Int64(1) ... 40 {
            for artifact in artifacts {
                let totalBytes = artifact.progressTotalBytes * 2
                let writtenBytes = totalBytes * round / 40
                reportProgress(
                    writtenBytes,
                    of: artifact,
                    expecting: totalBytes,
                    jobID: expectedJob.id,
                    to: harness.coordinator
                )
                expectedJob.setArtifactState(
                    .init(phase: .downloading, completedBytes: writtenBytes, expectedBytes: totalBytes),
                    for: artifact.relativePath
                )
                #expect(harness.coordinator.currentLiveProgress()?.fraction == expectedJob.downloadProgressFraction)
            }
        }
    }

    @Test func managerShowsProgressBetweenStepsAndKeepsItWhenRefreshed() throws {
        let harness = makeHarness(taskSnapshotProvider: { _ in [:] })
        defer { harness.cleanup() }
        let job = ModelBackgroundDownloadJob(modelID: .whisperBase)
        let artifact = try largestArtifact(for: job.modelID)
        try harness.store.save(job)
        reportProgress(1, of: artifact, jobID: job.id, to: harness.coordinator)
        let manager = ModelManager(
            modelLocator: harness.coordinator.modelLocator,
            backgroundJobStore: harness.store,
            lifecycleProvider: { _ in nil },
            backgroundDownloadCoordinator: harness.coordinator
        )
        let stateAtLastSave = manager.state(for: job.modelID)

        reportProgress(progressStepBytes(for: job) / 2, of: artifact, jobID: job.id, to: harness.coordinator)
        manager.showLiveDownloadProgress()
        let shownState = manager.state(for: job.modelID)
        manager.refreshStatus()

        #expect(shownState != stateAtLastSave)
        #expect(manager.state(for: job.modelID) == shownState)
    }

    @Test func progressOfANewTaskIsSavedAtOnce() throws {
        let harness = makeHarness(taskSnapshotProvider: { _ in [:] })
        defer { harness.cleanup() }
        let job = ModelBackgroundDownloadJob(modelID: .whisperBase)
        let artifact = try largestArtifact(for: job.modelID)
        try harness.store.save(job)

        reportProgress(2, of: artifact, jobID: job.id, taskIdentifier: 1, to: harness.coordinator)
        reportProgress(1, of: artifact, jobID: job.id, taskIdentifier: 2, to: harness.coordinator)

        #expect(harness.savedState(of: artifact)?.taskIdentifier == 2)
        #expect(harness.savedState(of: artifact)?.completedBytes == 2)
    }

    @Test func progressAfterSynchronizationRestoresTheDownloadingState() async throws {
        let harness = makeHarness(taskSnapshotProvider: { _ in [:] })
        defer { harness.cleanup() }
        let job = ModelBackgroundDownloadJob(modelID: .whisperBase)
        let artifact = try largestArtifact(for: job.modelID)
        try harness.store.save(job)
        reportProgress(1, of: artifact, jobID: job.id, to: harness.coordinator)

        _ = await harness.coordinator.synchronizeWithSystemTasks()
        #expect(harness.savedState(of: artifact)?.phase == .pending)

        reportProgress(2, of: artifact, jobID: job.id, to: harness.coordinator)
        #expect(harness.savedState(of: artifact)?.phase == .downloading)
    }

    @Test func failureIsSavedAtOnceBetweenProgressSteps() throws {
        let harness = makeHarness(taskSnapshotProvider: { _ in [:] })
        defer { harness.cleanup() }
        let job = ModelBackgroundDownloadJob(modelID: .whisperBase)
        let artifact = try largestArtifact(for: job.modelID)
        try harness.store.save(job)
        reportProgress(1, of: artifact, jobID: job.id, to: harness.coordinator)
        reportProgress(2, of: artifact, jobID: job.id, to: harness.coordinator)

        harness.coordinator.resumableDownloadTransport(
            harness.coordinator.transport,
            didComplete: ResumableDownloadTaskDescriptor(jobID: job.id, artifactID: artifact.relativePath),
            in: .foreground,
            error: URLError(.networkConnectionLost)
        )

        #expect(harness.savedState(of: artifact)?.phase == .failed)
        #expect(harness.savedState(of: artifact)?.completedBytes == 2)
        #expect(harness.store.load()?.finalizationState == .failed)
    }

    @Test func everyFinishedFileIsSavedAtOnceAndProgressReachesTheEnd() throws {
        let harness = makeHarness(taskSnapshotProvider: { _ in [:] })
        defer { harness.cleanup() }
        let job = ModelBackgroundDownloadJob(modelID: .parakeetTdtV3)
        try harness.store.save(job)

        for artifact in DictationModelCatalog.descriptor(for: job.modelID).artifacts {
            reportProgress(1, of: artifact, jobID: job.id, to: harness.coordinator)
            let downloadedURL = harness.rootURL.appendingPathComponent(UUID().uuidString)
            #expect(FileManager.default.createFile(atPath: downloadedURL.path, contents: nil))
            let handle = try FileHandle(forWritingTo: downloadedURL)
            try handle.truncate(atOffset: UInt64(artifact.progressTotalBytes))
            try handle.close()

            harness.coordinator.resumableDownloadTransport(
                harness.coordinator.transport,
                didFinishDownloading: ResumableDownloadTaskDescriptor(
                    jobID: job.id,
                    artifactID: artifact.relativePath
                ),
                to: downloadedURL,
                response: nil
            )

            #expect(harness.savedState(of: artifact)?.phase == .downloaded)
        }

        let finishedJob = try #require(harness.store.load())
        #expect(finishedJob.isReadyForFinalization)
        #expect(finishedJob.downloadProgressFraction == 1)
    }

    private func largestArtifact(for modelID: DictationModelID) throws -> DictationModelArtifact {
        try #require(
            DictationModelCatalog.descriptor(for: modelID).artifacts.max { $0.progressTotalBytes < $1.progressTotalBytes }
        )
    }

    private func progressStepBytes(for job: ModelBackgroundDownloadJob) -> Int64 {
        let expectedBytes = DictationModelCatalog.descriptor(for: job.modelID).artifacts.reduce(Int64(0)) {
            $0 + $1.progressTotalBytes
        }
        return Int64((Double(expectedBytes) * ResumableDownloadProgressStep.minimumFraction).rounded(.up))
    }

    private func reportProgress(
        _ totalBytesWritten: Int64,
        of artifact: DictationModelArtifact,
        expecting expectedBytes: Int64? = nil,
        jobID: UUID,
        taskIdentifier: Int = 1,
        to coordinator: ModelBackgroundDownloadCoordinator
    ) {
        coordinator.resumableDownloadTransport(
            coordinator.transport,
            didWriteDataFor: ResumableDownloadTaskDescriptor(jobID: jobID, artifactID: artifact.relativePath),
            taskIdentifier: taskIdentifier,
            totalBytesWritten: totalBytesWritten,
            totalBytesExpectedToWrite: expectedBytes ?? artifact.progressTotalBytes
        )
    }

    private func makeHarness(
        taskSnapshotProvider: ModelBackgroundDownloadCoordinator.TaskSnapshotProvider? = nil
    ) -> CoordinatorHarness {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let modelsURL = rootURL.appendingPathComponent("Models", isDirectory: true)
        let store = ModelBackgroundDownloadJobStore(
            fileManager: .default,
            jobURLProvider: { modelsURL.appendingPathComponent("model-download-job.json") }
        )
        let locator = InstalledDictationModelLocator(
            fileManager: .default,
            modelsDirectoryURL: modelsURL
        )
        let coordinator = ModelBackgroundDownloadCoordinator(
            fileManager: .default,
            jobStore: store,
            modelLocator: locator,
            taskSnapshotProvider: taskSnapshotProvider
        )
        return CoordinatorHarness(
            rootURL: rootURL,
            store: store,
            coordinator: coordinator,
            cancelsTransportTasksOnCleanup: taskSnapshotProvider == nil
        )
    }

    private func waitForLifecycleTransition(in transport: ResumableDownloadTransport) async {
        for _ in 0 ..< 1_000 where transport.isTransitioning {
            await Task.yield()
        }
    }

    private func waitForTask(
        _ task: URLSessionDownloadTask,
        in transport: ResumableDownloadTransport
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while ContinuousClock.now < deadline {
            let tasks = await transport.downloadTasks(in: .foreground)
            if tasks.contains(where: { $0.taskIdentifier == task.taskIdentifier }) {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }

        throw CoordinatorTestError.timedOutWaitingForTask
    }
}

private enum CoordinatorTestError: Error {
    case timedOutWaitingForTask
}

private struct CoordinatorHarness {
    let rootURL: URL
    let store: ModelBackgroundDownloadJobStore
    let coordinator: ModelBackgroundDownloadCoordinator
    let cancelsTransportTasksOnCleanup: Bool

    func savedState(of artifact: DictationModelArtifact) -> ModelBackgroundArtifactState? {
        store.load()?.artifactState(for: artifact.relativePath)
    }

    func cleanup() {
        if cancelsTransportTasksOnCleanup {
            coordinator.transport.cancelAllTasksWithoutWaiting()
        }
        try? FileManager.default.removeItem(at: rootURL)
    }
}

private final class EventCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedCount = 0

    nonisolated var count: Int {
        lock.withLock { recordedCount }
    }

    nonisolated func increment() {
        lock.withLock { recordedCount += 1 }
    }
}
