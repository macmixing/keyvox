import Foundation
import XCTest
import Darwin
@testable import KeyVox

@MainActor
final class ModelDownloaderTests: XCTestCase {
    func testRefreshOnInitTrueHydratesModelReady() throws {
        try withTemporaryDirectory { dir in
            let modelURL = dir
                .appendingPathComponent("Models", isDirectory: true)
                .appendingPathComponent("whisper", isDirectory: true)
                .appendingPathComponent("ggml-base.bin")
            try writeBytes(count: 12, to: modelURL)

            let downloader = ModelDownloader(
                fileManager: FileManager.default,
                modelURLOverride: modelURL,
                minGGMLBytes: 10,
                refreshOnInit: true
            )

            XCTAssertTrue(downloader.modelReady)
        }
    }

    func testRefreshOnInitFalseLeavesDefaultModelReadyStateUntilRefresh() throws {
        try withTemporaryDirectory { dir in
            let modelURL = dir
                .appendingPathComponent("Models", isDirectory: true)
                .appendingPathComponent("whisper", isDirectory: true)
                .appendingPathComponent("ggml-base.bin")
            try writeBytes(count: 12, to: modelURL)

            let downloader = ModelDownloader(
                fileManager: FileManager.default,
                modelURLOverride: modelURL,
                minGGMLBytes: 10,
                refreshOnInit: false
            )

            XCTAssertFalse(downloader.modelReady)
            downloader.refreshModelStatus()
            XCTAssertTrue(downloader.modelReady)
        }
    }

    func testRefreshModelStatusIsFalseWhenModelMissing() throws {
        try withTemporaryDirectory { dir in
            let downloader = makeDownloader(in: dir, minBytes: 10)

            downloader.refreshModelStatus()

            XCTAssertFalse(downloader.modelReady)
        }
    }

    func testRefreshModelStatusIsTrueWhenModelMeetsSizeThresholdAndNoZipExists() throws {
        try withTemporaryDirectory { dir in
            let downloader = makeDownloader(in: dir, minBytes: 10)
            try writeBytes(count: 12, to: downloader.modelURL)

            downloader.refreshModelStatus()

            XCTAssertTrue(downloader.modelReady)
        }
    }

    func testRefreshModelStatusIsFalseWhenModelBelowSizeThreshold() throws {
        try withTemporaryDirectory { dir in
            let downloader = makeDownloader(in: dir, minBytes: 10)
            try writeBytes(count: 5, to: downloader.modelURL)

            downloader.refreshModelStatus()

            XCTAssertFalse(downloader.modelReady)
        }
    }

    func testRefreshModelStatusIsFalseWhenCoreMLZipStillExists() throws {
        try withTemporaryDirectory { dir in
            let downloader = makeDownloader(in: dir, minBytes: 10)
            try writeBytes(count: 12, to: downloader.modelURL)
            try writeBytes(count: 1, to: coreMLZipURL(for: downloader.modelURL))

            downloader.refreshModelStatus()

            XCTAssertFalse(downloader.modelReady)
        }
    }

    func testRefreshModelStatusKeepsParakeetNotReadyWhenManifestIsMissing() throws {
        try withTemporaryDirectory { dir in
            let downloader = makeDownloader(in: dir, minBytes: 10)
            let descriptor = downloader.modelLocator.descriptor(for: .parakeetTdtV3)

            try FileManager.default.createDirectory(
                at: downloader.modelLocator.installRootURL(for: .parakeetTdtV3),
                withIntermediateDirectories: true
            )

            for artifact in descriptor.artifacts {
                let url = downloader.modelLocator.installedArtifactURL(
                    for: .parakeetTdtV3,
                    relativePath: artifact.relativePath
                )
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try Data([0x01]).write(to: url, options: .atomic)
            }

            downloader.refreshModelStatus()

            XCTAssertFalse(downloader.isModelReady(for: .parakeetTdtV3))
        }
    }

    func testUpdateTaskProgressAggregatesAcrossTasks() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [1, 2])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()

        downloader.updateTaskProgress(id: 1, written: 25, total: 100)
        downloader.updateTaskProgress(id: 2, written: 50, total: 100)

        try await waitForCondition {
            abs(downloader.progress - 0.375) < 0.0001
        }
        XCTAssertEqual(downloader.progress, 0.375, accuracy: 0.0001)
    }

    func testUpdateTaskProgressPreservesFallbackTotalWhenSessionReportsUnknownLength() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [801, 802])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()
        downloader.updateTaskProgress(id: 801, written: 32, total: -1)

        try await waitForCondition {
            downloader.taskProgressSnapshot[801]?.written == 32
        }

        XCTAssertEqual(downloader.taskProgressSnapshot[801]?.written, 32)
        XCTAssertEqual(downloader.taskProgressSnapshot[801]?.total, 140_000_000)
    }

    func testUpdateTaskProgressCapsProgressBelowOneUntilInstallFinishes() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let downloader = makeDownloader(in: dir, minBytes: 10)
        let descriptor = downloader.modelLocator.descriptor(for: .whisperBase)

        downloader.activeDownload = ModelDownloader.ActiveDownload(
            token: UUID(),
            modelID: .whisperBase,
            descriptor: descriptor
        )
        downloader.taskTokensByID[1] = downloader.activeDownload?.token
        downloader.taskTokensByID[2] = downloader.activeDownload?.token
        downloader.completedTaskIDs = [1, 2]
        downloader.taskProgress[1] = (100, 100)
        downloader.taskProgress[2] = (100, 100)
        downloader.updateDownloadState(
            DictationModelInstallState(
                isReady: false,
                isDownloading: true,
                progress: 0,
                errorMessage: nil
            ),
            for: .whisperBase
        )

        downloader.updateTaskProgress(id: 1, written: 100, total: 100)

        try await waitForCondition {
            downloader.progress == 0.99
        }

        XCTAssertEqual(downloader.progress, 0.99, accuracy: 0.0001)
    }

    func testDeleteModelRemovesArtifactsAndResetsPublishedState() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let downloader = makeDownloader(in: dir, minBytes: 10)
        try writeBytes(count: 12, to: downloader.modelURL)
        let zipURL = coreMLZipURL(for: downloader.modelURL)
        let coreMLDir = coreMLDirURL(for: downloader.modelURL)
        try writeBytes(count: 1, to: zipURL)
        try FileManager.default.createDirectory(at: coreMLDir, withIntermediateDirectories: true)

        downloader.progress = 0.9
        downloader.errorMessage = "bad state"
        downloader.modelReady = true

        downloader.deleteModel()

        try await waitForCondition {
            downloader.progress == 0 &&
            downloader.errorMessage == nil &&
            downloader.modelReady == false
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: downloader.modelURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: zipURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: coreMLDir.path))
    }

    func testDeleteModelByIDRemovesParakeetInstallAndResetsState() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let downloader = makeDownloader(in: dir, minBytes: 10)
        let descriptor = downloader.modelLocator.descriptor(for: .parakeetTdtV3)
        try FileManager.default.createDirectory(
            at: downloader.modelLocator.installRootURL(for: .parakeetTdtV3),
            withIntermediateDirectories: true
        )
        for artifact in descriptor.artifacts.prefix(1) {
            let url = downloader.modelLocator.installedArtifactURL(
                for: .parakeetTdtV3,
                relativePath: artifact.relativePath
            )
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data([0x01]).write(to: url, options: .atomic)
        }

        downloader.deleteModel(withID: .parakeetTdtV3)

        try await waitForCondition {
            downloader.isModelReady(for: .parakeetTdtV3) == false
        }

        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: downloader.modelLocator.installRootURL(for: .parakeetTdtV3).path
            )
        )
    }

    func testDownloadBaseModelInitializesTaskProgressAndResumesTasks() {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [101, 202])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()

        XCTAssertTrue(downloader.isDownloading)
        XCTAssertEqual(downloader.progress, 0, accuracy: 0.0001)
        XCTAssertNil(downloader.errorMessage)
        XCTAssertEqual(sessionFactory.makeCount, 1)
        XCTAssertEqual(sessionFactory.createdSession.files.count, 2)
        XCTAssertEqual(sessionFactory.createdSession.tasks[0].resumeCalls, 1)
        XCTAssertEqual(sessionFactory.createdSession.tasks[1].resumeCalls, 1)

        let snapshot = downloader.taskProgressSnapshot
        XCTAssertEqual(snapshot[101]?.written, 0)
        XCTAssertEqual(snapshot[101]?.total, 140_000_000)
        XCTAssertEqual(snapshot[202]?.written, 0)
        XCTAssertEqual(snapshot[202]?.total, 50_000_000)
    }

    func testDownloadBaseModelIsGuardedWhenAlreadyDownloading() {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [301, 302])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()
        downloader.downloadBaseModel()

        XCTAssertEqual(sessionFactory.makeCount, 1)
        XCTAssertEqual(sessionFactory.createdSession.files.count, 2)
    }

    func testDownloadBaseModelStopsBeforeStartingWhenDiskSpaceIsInsufficient() {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [401, 402])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            requiredDownloadBytes: 1_000,
            freeSpaceProvider: { _ in 200 },
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()

        XCTAssertFalse(downloader.isDownloading)
        XCTAssertEqual(downloader.progress, 0, accuracy: 0.0001)
        XCTAssertEqual(sessionFactory.makeCount, 0)
        XCTAssertTrue(downloader.taskProgressSnapshot.isEmpty)
        XCTAssertNotNil(downloader.errorMessage)
        XCTAssertTrue(downloader.errorMessage?.contains("Not enough free disk space") == true)
    }

    func testDefaultFreeSpaceProviderReportsSpaceOutsideTheStartupDataVolume() throws {
        let volumeURL = URL(fileURLWithPath: "/System/Volumes/Preboot", isDirectory: true)

        let availableBytes = try XCTUnwrap(ModelDownloader.defaultFreeSpaceProvider(at: volumeURL))

        XCTAssertGreaterThan(availableBytes, 0)
    }

    func testHandleDownloadFailureResetsDownloadStateAndShowsLowDiskMessage() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [501, 502])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()
        downloader.updateTaskProgress(id: 501, written: 40, total: 100)
        downloader.updateTaskProgress(id: 502, written: 20, total: 100)
        try await waitForCondition { downloader.progress >= 0.30 }

        let error = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        downloader.handleDownloadFailure(taskIdentifier: 501, error: error)

        try await waitForCondition {
            !downloader.isDownloading &&
            downloader.progress == 0 &&
            downloader.taskProgressSnapshot.isEmpty &&
            downloader.errorMessage != nil
        }

        XCTAssertTrue(downloader.errorMessage?.contains("low disk space") == true)
        XCTAssertEqual(sessionFactory.createdSession.cancelCalls, 1)
    }

    func testRetryAfterFailureOnlyDownloadsFilesThatAreMissing() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [901, 902])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()
        let finishedFile = sessionFactory.createdSession.files[0]
        let interruptedFile = sessionFactory.createdSession.files[1]
        try writeBytes(count: 12, to: finishedFile.destinationURL)
        downloader.handleDownloadCompletion(taskIdentifier: 901)
        downloader.handleDownloadFailure(taskIdentifier: 902, error: URLError(.networkConnectionLost))
        try await waitForCondition { !downloader.isDownloading }

        XCTAssertFalse(downloader.modelReady)
        downloader.downloadBaseModel()

        XCTAssertEqual(sessionFactory.makeCount, 2)
        XCTAssertEqual(sessionFactory.createdSession.files, [interruptedFile])
        XCTAssertGreaterThan(downloader.progress, 0)
        XCTAssertTrue(downloader.isDownloading)
    }

    func testDiskSpaceCheckOnlyCountsWhatIsStillNeeded() throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let required = DictationModelCatalog.descriptor(for: .whisperBase).requiredDownloadBytes
        let sessionFactory = RecordingSessionFactory(taskIDs: [1, 2])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            freeSpaceProvider: { _ in required - 10 },
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()
        XCTAssertEqual(sessionFactory.makeCount, 0)

        let artifact = try XCTUnwrap(DictationModelCatalog.descriptor(for: .whisperBase).artifacts.first)
        try writeBytes(count: 10, to: downloader.resumableFile(for: artifact, modelID: .whisperBase).partialURL)
        downloader.downloadBaseModel()

        XCTAssertEqual(sessionFactory.makeCount, 1)
        XCTAssertTrue(downloader.isDownloading)
    }

    func testDeleteModelStopsItsDownloadAndRemovesPartialData() throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [1, 2])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )
        downloader.downloadBaseModel()
        let partialURL = sessionFactory.createdSession.files[0].partialURL
        try writeBytes(count: 12, to: partialURL)

        downloader.deleteModel()

        XCTAssertEqual(sessionFactory.createdSession.cancelCalls, 1)
        XCTAssertNil(downloader.activeDownload)
        XCTAssertFalse(downloader.isDownloading)
        XCTAssertFalse(FileManager.default.fileExists(atPath: partialURL.path))
    }

    func testDeleteDuringInstallKeepsANewDownloadOutUntilTheInstallEnds() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [1, 2])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )
        for artifact in DictationModelCatalog.descriptor(for: .whisperBase).artifacts {
            let file = downloader.resumableFile(for: artifact, modelID: .whisperBase)
            try writeBytes(count: 12, to: file.destinationURL)
        }
        downloader.downloadBaseModel()
        XCTAssertTrue(sessionFactory.createdSession.files.isEmpty)

        downloader.deleteModel()
        downloader.downloadBaseModel()

        XCTAssertEqual(sessionFactory.makeCount, 1)
        try await waitForCondition { downloader.activeDownload == nil }
        XCTAssertFalse(downloader.isModelReady(for: .whisperBase))
    }

    func testTaskIdentifiersAreNotReusedByALaterAttempt() throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let delegate = DownloadDelegate(downloader: makeDownloader(in: dir, minBytes: 10))
        let file = ResumableFile(
            remoteURL: URL(string: "https://example.com/model.bin")!,
            destinationURL: dir.appendingPathComponent("model.bin"),
            expectedSHA256: ""
        )

        let identifiers = (0..<2).map { _ in
            ResumableModelDownloadSession(delegate: delegate).downloadTask(for: file).taskIdentifier
        }

        XCTAssertNotEqual(identifiers[0], identifiers[1])
    }

    func testLaunchDiscardsInterruptedDownloads() throws {
        try withTemporaryDirectory { dir in
            let locator = InstalledDictationModelLocator(fileManager: .default, appSupportRootURL: dir)
            let stagingRootURLs = DictationModelID.allCases.map(locator.stagingRootURL(for:))
            for url in stagingRootURLs {
                try writeBytes(count: 1, to: url.appendingPathComponent("file.partial"))
            }

            _ = makeDownloader(in: dir, minBytes: 10)

            for url in stagingRootURLs {
                XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
            }
        }
    }

    func testEveryModelFileHasAChecksum() {
        for modelID in DictationModelID.allCases {
            for artifact in DictationModelCatalog.descriptor(for: modelID).artifacts {
                XCTAssertEqual(artifact.expectedSHA256.count, 64, artifact.relativePath)
            }
        }
    }

    func testDownloadBaseModelPreviewLowDiskErrorFromEnvironmentSkipsNetwork() {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [601, 602])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            environmentProvider: { [MacRuntimeFlags.modelDownloadPreviewErrorEnvironmentKey: "low_disk"] },
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()

        XCTAssertFalse(downloader.isDownloading)
        XCTAssertEqual(downloader.progress, 0, accuracy: 0.0001)
        XCTAssertTrue(downloader.taskProgressSnapshot.isEmpty)
        XCTAssertEqual(sessionFactory.makeCount, 0)
        XCTAssertEqual(
            downloader.errorMessage,
            "Model download failed due to low disk space. Free space and try again."
        )
    }

    func testDownloadBaseModelPreviewGenericErrorFromEnvironmentSkipsNetwork() {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionFactory = RecordingSessionFactory(taskIDs: [701, 702])
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            environmentProvider: { [MacRuntimeFlags.modelDownloadPreviewErrorEnvironmentKey: "generic"] },
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadBaseModel()

        XCTAssertFalse(downloader.isDownloading)
        XCTAssertEqual(downloader.progress, 0, accuracy: 0.0001)
        XCTAssertTrue(downloader.taskProgressSnapshot.isEmpty)
        XCTAssertEqual(sessionFactory.makeCount, 0)
        XCTAssertEqual(
            downloader.errorMessage,
            "Model download failed. Check your network/storage and retry."
        )
    }

    func testDownloadModelByIDInitializesParakeetTasks() {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let taskIDs = Array(1...DictationModelCatalog.descriptor(for: .parakeetTdtV3).artifacts.count)
        let sessionFactory = RecordingSessionFactory(taskIDs: taskIDs)
        let downloader = makeDownloader(
            in: dir,
            minBytes: 10,
            makeDownloadSession: sessionFactory.makeSession(delegate:)
        )

        downloader.downloadModel(withID: .parakeetTdtV3)

        XCTAssertTrue(downloader.isDownloading(for: .parakeetTdtV3))
        XCTAssertEqual(sessionFactory.makeCount, 1)
        XCTAssertEqual(
            sessionFactory.createdSession.files.count,
            DictationModelCatalog.descriptor(for: .parakeetTdtV3).artifacts.count
        )
    }

    func testLegacyParakeetInstallStaysReadyAndRequiresUpdate() throws {
        try withTemporaryDirectory { dir in
            let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
            try ParakeetInstallFixture.writeInstall(
                ParakeetInstallFixture.legacyArtifacts,
                at: downloader.modelLocator.installRootURL(for: .parakeetTdtV3)
            )

            downloader.refreshModelStatus()

            XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3))
            XCTAssertTrue(downloader.requiresArtifactUpdate(for: .parakeetTdtV3))
            XCTAssertNotNil(downloader.modelLocator.resolvedParakeetModelDirectoryURL())
        }
    }

    func testCurrentParakeetInstallIsReadyWithoutUpdate() throws {
        try withTemporaryDirectory { dir in
            let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
            try ParakeetInstallFixture.writeInstall(
                ParakeetInstallFixture.currentArtifacts,
                at: downloader.modelLocator.installRootURL(for: .parakeetTdtV3)
            )

            downloader.refreshModelStatus()

            XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3))
            XCTAssertFalse(downloader.requiresArtifactUpdate(for: .parakeetTdtV3))
        }
    }

    func testMissingParakeetInstallDoesNotRequireUpdate() throws {
        try withTemporaryDirectory { dir in
            let downloader = ParakeetInstallFixture.makeDownloader(in: dir)

            downloader.refreshModelStatus()

            XCTAssertFalse(downloader.requiresArtifactUpdate(for: .parakeetTdtV3))
        }
    }

    func testRefreshNoticesParakeetFilesRemovedAndRestoredBetweenChecks() throws {
        try withTemporaryDirectory { dir in
            let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
            let installRootURL = downloader.modelLocator.installRootURL(for: .parakeetTdtV3)

            for artifacts in [ParakeetInstallFixture.currentArtifacts, ParakeetInstallFixture.legacyArtifacts] {
                try ParakeetInstallFixture.writeInstall(artifacts, at: installRootURL)
                downloader.refreshModelStatus()
                XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3))

                for artifact in artifacts {
                    let artifactURL = downloader.modelLocator.installedArtifactURL(
                        for: .parakeetTdtV3,
                        relativePath: artifact.relativePath
                    )
                    let removedURL = dir.appendingPathComponent("removed", isDirectory: false)

                    try FileManager.default.moveItem(at: artifactURL, to: removedURL)
                    downloader.refreshModelStatus()
                    XCTAssertFalse(downloader.isModelReady(for: .parakeetTdtV3), artifact.relativePath)
                    XCTAssertNil(downloader.modelLocator.resolvedParakeetModelDirectoryURL(), artifact.relativePath)

                    try FileManager.default.moveItem(at: removedURL, to: artifactURL)
                    downloader.refreshModelStatus()
                    XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3), artifact.relativePath)
                    XCTAssertNotNil(downloader.modelLocator.resolvedParakeetModelDirectoryURL(), artifact.relativePath)
                }

                try FileManager.default.removeItem(at: installRootURL)
                downloader.refreshModelStatus()
                XCTAssertFalse(downloader.isModelReady(for: .parakeetTdtV3))
                XCTAssertNil(downloader.modelLocator.resolvedParakeetModelDirectoryURL())
            }
        }
    }

    func testParakeetFolderLinkedOutsideInstallIsNotReady() throws {
        try withTemporaryDirectory { dir in
            let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
            let installRootURL = downloader.modelLocator.installRootURL(for: .parakeetTdtV3)
            try ParakeetInstallFixture.writeInstall(ParakeetInstallFixture.currentArtifacts, at: installRootURL)
            downloader.refreshModelStatus()
            XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3))

            let folderNames = Set(ParakeetInstallFixture.currentArtifacts.compactMap { artifact -> String? in
                let components = artifact.relativePath.split(separator: "/")
                return components.count > 1 ? components.first.map(String.init) : nil
            })
            XCTAssertFalse(folderNames.isEmpty)

            // One location is shallower than the install folder and one is deeper, so neither
            // path depth nor path contents alone can be what rejects the link.
            let outsideRootURLs = [
                dir,
                installRootURL.pathComponents.indices.reduce(dir) { url, index in
                    url.appendingPathComponent("outside-\(index)", isDirectory: true)
                }
            ]

            for outsideRootURL in outsideRootURLs {
                try FileManager.default.createDirectory(at: outsideRootURL, withIntermediateDirectories: true)

                for folderName in folderNames {
                    let folderURL = installRootURL.appendingPathComponent(folderName, isDirectory: true)
                    let outsideURL = outsideRootURL.appendingPathComponent(folderName, isDirectory: true)

                    try FileManager.default.moveItem(at: folderURL, to: outsideURL)
                    try FileManager.default.createSymbolicLink(at: folderURL, withDestinationURL: outsideURL)
                    downloader.refreshModelStatus()
                    XCTAssertFalse(downloader.isModelReady(for: .parakeetTdtV3), outsideURL.path)

                    try FileManager.default.removeItem(at: folderURL)
                    try FileManager.default.moveItem(at: outsideURL, to: folderURL)
                    downloader.refreshModelStatus()
                    XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3), folderName)
                }
            }
        }
    }

    func testRefreshFollowsRelinkedParakeetInstallFolder() throws {
        try withTemporaryDirectory { dir in
            let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
            let installRootURL = downloader.modelLocator.installRootURL(for: .parakeetTdtV3)
            let firstURL = dir.appendingPathComponent("first", isDirectory: true)
            let secondURL = dir.appendingPathComponent("second", isDirectory: true)
            let emptyURL = dir.appendingPathComponent("empty", isDirectory: true)
            try ParakeetInstallFixture.writeInstall(ParakeetInstallFixture.currentArtifacts, at: firstURL)
            try ParakeetInstallFixture.writeInstall(ParakeetInstallFixture.currentArtifacts, at: secondURL)
            try FileManager.default.createDirectory(at: emptyURL, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(
                at: installRootURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            for (destinationURL, isReady) in [(firstURL, true), (secondURL, true), (emptyURL, false), (firstURL, true)] {
                try? FileManager.default.removeItem(at: installRootURL)
                try FileManager.default.createSymbolicLink(at: installRootURL, withDestinationURL: destinationURL)
                downloader.refreshModelStatus()
                XCTAssertEqual(
                    downloader.isModelReady(for: .parakeetTdtV3),
                    isReady,
                    destinationURL.lastPathComponent
                )
            }
        }
    }

    func testStagedInstallSwapKeepsReplacedInstallUntilDiscarded() throws {
        try withTemporaryDirectory { dir in
            let installRootURL = dir.appendingPathComponent("install", isDirectory: true)
            let stagedRootURL = dir.appendingPathComponent("staged", isDirectory: true)
            let previousRootURL = dir.appendingPathComponent("previous", isDirectory: true)
            try writeBytes(count: 1, to: installRootURL.appendingPathComponent("old"))
            try writeBytes(count: 1, to: stagedRootURL.appendingPathComponent("new"))
            let swap = StagedModelInstallSwap(fileManager: .default)

            try swap.install(
                stagedRootURL: stagedRootURL,
                installRootURL: installRootURL,
                previousRootURL: previousRootURL
            )

            XCTAssertTrue(FileManager.default.fileExists(atPath: installRootURL.appendingPathComponent("new").path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: previousRootURL.appendingPathComponent("old").path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: stagedRootURL.path))

            swap.discardPrevious(previousRootURL: previousRootURL)

            XCTAssertFalse(FileManager.default.fileExists(atPath: previousRootURL.path))
        }
    }

    func testStagedInstallSwapRestoresReplacedInstall() throws {
        try withTemporaryDirectory { dir in
            let installRootURL = dir.appendingPathComponent("install", isDirectory: true)
            let stagedRootURL = dir.appendingPathComponent("staged", isDirectory: true)
            let previousRootURL = dir.appendingPathComponent("previous", isDirectory: true)
            try writeBytes(count: 1, to: installRootURL.appendingPathComponent("old"))
            try writeBytes(count: 1, to: stagedRootURL.appendingPathComponent("new"))
            let swap = StagedModelInstallSwap(fileManager: .default)
            try swap.install(
                stagedRootURL: stagedRootURL,
                installRootURL: installRootURL,
                previousRootURL: previousRootURL
            )

            try swap.restorePrevious(installRootURL: installRootURL, previousRootURL: previousRootURL)

            XCTAssertTrue(FileManager.default.fileExists(atPath: installRootURL.appendingPathComponent("old").path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: installRootURL.appendingPathComponent("new").path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: previousRootURL.path))
        }
    }

    func testParakeetInstallWarmsUpBeforeReportingFinished() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
        try ParakeetInstallFixture.writeInstall(
            ParakeetInstallFixture.currentArtifacts,
            at: downloader.modelLocator.installRootURL(for: .parakeetTdtV3)
        )
        try ParakeetInstallFixture.writeInstall(
            ParakeetInstallFixture.legacyArtifacts,
            at: downloader.modelLocator.previousInstallRootURL(for: .parakeetTdtV3)
        )
        beginActiveParakeetInstall(on: downloader)
        var stateDuringWarmUp: DictationModelInstallState?
        downloader.postInstallPreparation = { [weak downloader] modelID in
            stateDuringWarmUp = await MainActor.run { downloader?.state(for: modelID) }
        }

        downloader.completeSuccessfulDownload(for: .parakeetTdtV3)

        try await waitForCondition {
            downloader.activeDownload == nil
        }

        XCTAssertEqual(stateDuringWarmUp?.phase, .warmingUp)
        XCTAssertEqual(stateDuringWarmUp?.isDownloading, true)
        XCTAssertFalse(downloader.isDownloading(for: .parakeetTdtV3))
        XCTAssertNil(downloader.errorMessage(for: .parakeetTdtV3))
        XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3))
        XCTAssertFalse(downloader.requiresArtifactUpdate(for: .parakeetTdtV3))
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: downloader.modelLocator.previousInstallRootURL(for: .parakeetTdtV3).path
            )
        )
    }

    func testParakeetWarmUpFailureRestoresReplacedInstallAndFails() async throws {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
        try ParakeetInstallFixture.writeInstall(
            ParakeetInstallFixture.currentArtifacts,
            at: downloader.modelLocator.installRootURL(for: .parakeetTdtV3)
        )
        try ParakeetInstallFixture.writeInstall(
            ParakeetInstallFixture.legacyArtifacts,
            at: downloader.modelLocator.previousInstallRootURL(for: .parakeetTdtV3)
        )
        beginActiveParakeetInstall(on: downloader)
        downloader.postInstallPreparation = { _ in
            throw NSError(domain: "ModelDownloaderTests", code: 1)
        }

        downloader.completeSuccessfulDownload(for: .parakeetTdtV3)

        try await waitForCondition {
            downloader.errorMessage(for: .parakeetTdtV3) != nil
        }

        XCTAssertFalse(downloader.isDownloading(for: .parakeetTdtV3))
        XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3))
        XCTAssertTrue(downloader.requiresArtifactUpdate(for: .parakeetTdtV3))
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: downloader.modelLocator.previousInstallRootURL(for: .parakeetTdtV3).path
            )
        )
    }

    func testLaunchDiscardsReplacedInstallWhenNewInstallIsIntact() throws {
        try withTemporaryDirectory { dir in
            let locator = InstalledDictationModelLocator(fileManager: .default, appSupportRootURL: dir)
            try ParakeetInstallFixture.writeInstall(
                ParakeetInstallFixture.currentArtifacts,
                at: locator.installRootURL(for: .parakeetTdtV3)
            )
            try ParakeetInstallFixture.writeInstall(
                ParakeetInstallFixture.legacyArtifacts,
                at: locator.previousInstallRootURL(for: .parakeetTdtV3)
            )

            let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
            downloader.refreshModelStatus()

            XCTAssertFalse(FileManager.default.fileExists(atPath: locator.previousInstallRootURL(for: .parakeetTdtV3).path))
            XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3))
            XCTAssertFalse(downloader.requiresArtifactUpdate(for: .parakeetTdtV3))
        }
    }

    func testLaunchRestoresReplacedInstallWhenNewInstallIsIncomplete() throws {
        try withTemporaryDirectory { dir in
            let locator = InstalledDictationModelLocator(fileManager: .default, appSupportRootURL: dir)
            try writeBytes(
                count: 1,
                to: locator.installRootURL(for: .parakeetTdtV3).appendingPathComponent("config.json")
            )
            try ParakeetInstallFixture.writeInstall(
                ParakeetInstallFixture.legacyArtifacts,
                at: locator.previousInstallRootURL(for: .parakeetTdtV3)
            )

            let downloader = ParakeetInstallFixture.makeDownloader(in: dir)
            downloader.refreshModelStatus()

            XCTAssertFalse(FileManager.default.fileExists(atPath: locator.previousInstallRootURL(for: .parakeetTdtV3).path))
            XCTAssertTrue(downloader.isModelReady(for: .parakeetTdtV3))
            XCTAssertTrue(downloader.requiresArtifactUpdate(for: .parakeetTdtV3))
        }
    }

    private func beginActiveParakeetInstall(on downloader: ModelDownloader) {
        downloader.activeDownload = ModelDownloader.ActiveDownload(
            token: UUID(),
            modelID: .parakeetTdtV3,
            descriptor: downloader.modelLocator.descriptor(for: .parakeetTdtV3)
        )
        downloader.updateDownloadState(
            DictationModelInstallState(isReady: true, isDownloading: true, progress: 0.99, errorMessage: nil),
            for: .parakeetTdtV3
        )
    }

    private func makeDownloader(
        in directory: URL,
        minBytes: Int64,
        requiredDownloadBytes: Int64 = 220_000_000,
        freeSpaceProvider: @escaping ModelDownloader.FreeSpaceProvider = { _ in nil },
        environmentProvider: @escaping ModelDownloader.EnvironmentProvider = { [:] },
        makeDownloadSession: @escaping ModelDownloader.SessionFactory = { delegate in
            RecordingSessionFactory(taskIDs: [1, 2]).makeSession(delegate: delegate)
        }
    ) -> ModelDownloader {
        let modelURL = directory
            .appendingPathComponent("Models", isDirectory: true)
            .appendingPathComponent("whisper", isDirectory: true)
            .appendingPathComponent("ggml-base.bin")

        return ModelDownloader(
            fileManager: FileManager.default,
            modelURLOverride: modelURL,
            minGGMLBytes: minBytes,
            refreshOnInit: false,
            requiredDownloadBytes: requiredDownloadBytes,
            freeSpaceProvider: freeSpaceProvider,
            environmentProvider: environmentProvider,
            makeDownloadSession: makeDownloadSession
        )
    }

    private func coreMLZipURL(for modelURL: URL) -> URL {
        modelURL
            .deletingLastPathComponent()
            .appendingPathComponent("ggml-base-encoder.mlmodelc.zip", isDirectory: false)
    }

    private func coreMLDirURL(for modelURL: URL) -> URL {
        modelURL
            .deletingLastPathComponent()
            .appendingPathComponent("ggml-base-encoder.mlmodelc", isDirectory: true)
    }

    private func writeBytes(count: Int, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = Data(repeating: 0x61, count: count)
        try data.write(to: url)
    }

    private func makeTempDirectory() -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("KeyVoxTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}

private final class RecordingSessionFactory {
    private let taskIDs: [Int]
    private(set) var makeCount = 0
    private(set) var createdSession: RecordingDownloadSession!

    init(taskIDs: [Int]) {
        self.taskIDs = taskIDs
    }

    func makeSession(delegate: DownloadDelegate) -> ModelDownloadSessioning {
        _ = delegate
        makeCount += 1
        createdSession = RecordingDownloadSession(taskIDs: taskIDs)
        return createdSession
    }
}

private final class RecordingDownloadSession: ModelDownloadSessioning {
    private let taskIDs: [Int]
    private var nextIndex = 0
    private(set) var files: [ResumableFile] = []
    private(set) var cancelCalls = 0
    private(set) var tasks: [RecordingDownloadTask] = []

    init(taskIDs: [Int]) {
        self.taskIDs = taskIDs
    }

    func cancel() {
        cancelCalls += 1
    }

    func downloadTask(for file: ResumableFile) -> ModelDownloadTasking {
        files.append(file)
        let task = RecordingDownloadTask(taskIdentifier: taskIDs[nextIndex])
        nextIndex += 1
        tasks.append(task)
        return task
    }
}

private final class RecordingDownloadTask: ModelDownloadTasking {
    let taskIdentifier: Int
    private(set) var resumeCalls = 0

    init(taskIdentifier: Int) {
        self.taskIdentifier = taskIdentifier
    }

    func resume() {
        resumeCalls += 1
    }
}
