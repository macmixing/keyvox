import CryptoKit
import Foundation
import XCTest
@testable import KeyVox

@MainActor
final class MacLocalRewriteModelManagerTests: XCTestCase {
    func testSuccessfulDownloadWritesArtifactAndManifest() async throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let payload = Data("local model".utf8)
        let descriptor = descriptor(expectedSHA256: sha256Hex(payload))
        let manager = MacLocalRewriteModelManager(
            appSupportRootURL: directory,
            descriptor: descriptor,
            download: downloadReturning(payload, in: directory)
        )

        manager.downloadModel()
        let installTask = try XCTUnwrap(manager.installTask)
        await installTask.value

        XCTAssertEqual(manager.installState, .ready)
        XCTAssertTrue(manager.isModelReady())
        let installedURL = try XCTUnwrap(manager.installedModelURL())
        XCTAssertEqual(try Data(contentsOf: installedURL), payload)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: directory
                    .appendingPathComponent("Models/rewrite/test-vibes-model/install-manifest.json")
                    .path
            )
        )
    }

    func testSHA256MismatchFailsDeterministically() async throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manager = MacLocalRewriteModelManager(
            appSupportRootURL: directory,
            descriptor: descriptor(expectedSHA256: sha256Hex(Data("expected".utf8))),
            download: downloadReturning(Data("actual".utf8), in: directory)
        )

        manager.downloadModel()
        let installTask = try XCTUnwrap(manager.installTask)
        await installTask.value

        XCTAssertFalse(manager.isModelReady())
        XCTAssertEqual(manager.errorMessage, MacLocalRewriteModelInstallError.integrityCheckFailed.localizedDescription)
    }

    func testDeleteModelInvalidatesInstalledModel() async throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let payload = Data("local model".utf8)
        let manager = MacLocalRewriteModelManager(
            appSupportRootURL: directory,
            descriptor: descriptor(expectedSHA256: sha256Hex(payload)),
            download: downloadReturning(payload, in: directory)
        )
        var didInvalidate = false
        manager.onDidInvalidateInstalledModel = {
            didInvalidate = true
        }
        manager.downloadModel()
        let installTask = try XCTUnwrap(manager.installTask)
        await installTask.value

        manager.deleteModel()

        XCTAssertTrue(didInvalidate)
        XCTAssertFalse(manager.isModelReady())
        XCTAssertNil(manager.installedModelURL())
    }

    func testInsufficientDiskSpaceFailsWithoutDownloading() async throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let payload = Data("local model".utf8)
        let descriptor = descriptor(expectedSHA256: sha256Hex(payload))
        let requiredBytes = descriptor.artifact.progressTotalBytes
        let download = downloadReturning(payload, in: directory)
        let downloadStarted = expectation(description: "Download started")
        downloadStarted.isInverted = true
        let manager = MacLocalRewriteModelManager(
            appSupportRootURL: directory,
            descriptor: descriptor,
            freeSpaceProvider: { _ in requiredBytes - 1 },
            download: { url, progress in
                downloadStarted.fulfill()
                return try await download(url, progress)
            }
        )

        manager.downloadModel()
        let installTask = try XCTUnwrap(manager.installTask)
        await installTask.value

        await fulfillment(of: [downloadStarted], timeout: 0)
        XCTAssertFalse(manager.isModelReady())
        XCTAssertEqual(
            manager.errorMessage,
            ModelDownloader.insufficientDiskSpaceMessage(
                requiredBytes: requiredBytes,
                availableBytes: requiredBytes - 1
            )
        )
    }

    func testExactOrUnknownDiskSpaceDoesNotBlockDownload() async throws {
        let payload = Data("local model".utf8)
        let descriptor = descriptor(expectedSHA256: sha256Hex(payload))

        for availableBytes in [descriptor.artifact.progressTotalBytes, nil] {
            let directory = makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let manager = MacLocalRewriteModelManager(
                appSupportRootURL: directory,
                descriptor: descriptor,
                freeSpaceProvider: { _ in availableBytes },
                download: downloadReturning(payload, in: directory)
            )

            manager.downloadModel()
            let installTask = try XCTUnwrap(manager.installTask)
            await installTask.value

            XCTAssertEqual(manager.installState, .ready)
        }
    }

    func testDiskSpaceIsReadAfterPreviousStagedFilesAreRemoved() async throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let payload = Data("local model".utf8)
        let descriptor = descriptor(expectedSHA256: sha256Hex(payload))
        let requiredBytes = descriptor.artifact.progressTotalBytes
        let stagedArtifactURL = directory
            .appendingPathComponent("Models/rewrite/.staging/\(descriptor.id)", isDirectory: true)
            .appendingPathComponent(descriptor.artifact.filename, isDirectory: false)
        try FileManager.default.createDirectory(
            at: stagedArtifactURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try payload.write(to: stagedArtifactURL)
        let manager = MacLocalRewriteModelManager(
            appSupportRootURL: directory,
            descriptor: descriptor,
            freeSpaceProvider: { _ in
                FileManager.default.fileExists(atPath: stagedArtifactURL.path) ? 0 : requiredBytes
            },
            download: downloadReturning(payload, in: directory)
        )

        manager.downloadModel()
        let installTask = try XCTUnwrap(manager.installTask)
        await installTask.value

        XCTAssertEqual(manager.installState, .ready)
    }

    func testDeletedDownloadLeavesANewerOneAlone() async throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let payload = Data("local model".utf8)
        let downloadedURL = directory.appendingPathComponent("download", isDirectory: false)
        try payload.write(to: downloadedURL)
        let (firstReply, firstServer) = AsyncStream.makeStream(of: URL.self)
        defer { firstServer.finish() }
        let (secondReply, secondServer) = AsyncStream.makeStream(of: URL.self)
        let replies = ReplyQueue([firstReply, secondReply])
        let manager = MacLocalRewriteModelManager(
            appSupportRootURL: directory,
            descriptor: descriptor(expectedSHA256: sha256Hex(payload)),
            download: { _, _ in
                for await url in replies.next() { return url }
                throw CancellationError()
            }
        )
        manager.downloadModel()
        let deletedTask = try XCTUnwrap(manager.installTask)
        try await waitForCondition { replies.count == 1 }

        manager.deleteModel()
        XCTAssertEqual(manager.installState, .notInstalled)
        manager.downloadModel()
        let newerTask = try XCTUnwrap(manager.installTask)
        await deletedTask.value

        XCTAssertEqual(manager.installTask, newerTask)
        secondServer.yield(downloadedURL)
        await newerTask.value
        XCTAssertEqual(manager.installState, .ready)
    }

    func testLaunchDiscardsInterruptedDownload() throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let descriptor = descriptor(expectedSHA256: sha256Hex(Data()))
        let stagingRootURL = directory
            .appendingPathComponent("Models/rewrite/.staging", isDirectory: true)
            .appendingPathComponent(descriptor.id, isDirectory: true)
        try FileManager.default.createDirectory(at: stagingRootURL, withIntermediateDirectories: true)

        _ = MacLocalRewriteModelManager(appSupportRootURL: directory, descriptor: descriptor)

        XCTAssertFalse(FileManager.default.fileExists(atPath: stagingRootURL.path))
    }

    private func descriptor(expectedSHA256: String) -> MacLocalRewriteModelDescriptor {
        MacLocalRewriteModelDescriptor(
            id: "test-vibes-model",
            displayName: "Test Vibes Model",
            sourceRepository: "Test/Model",
            artifact: MacLocalRewriteModelArtifact(
                filename: "test-vibes-model.gguf",
                remoteURL: URL(string: "https://example.com/test-vibes-model.gguf")!,
                expectedSHA256: expectedSHA256,
                progressTotalBytes: 11
            )
        )
    }

    private func downloadReturning(
        _ data: Data,
        in directory: URL
    ) -> MacLocalRewriteModelManager.DownloadClosure {
        { _, progress in
            progress(.complete)
            let url = directory
                .appendingPathComponent("download-\(UUID().uuidString)", isDirectory: false)
            try data.write(to: url, options: .atomic)
            return url
        }
    }

    private func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func makeTemporaryDirectory() -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacLocalRewriteModelManagerTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}

private nonisolated final class ReplyQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var replies: [AsyncStream<URL>]

    var count: Int { lock.withLock { replies.count } }

    init(_ replies: [AsyncStream<URL>]) {
        self.replies = replies
    }

    func next() -> AsyncStream<URL> {
        lock.withLock { replies.removeFirst() }
    }
}
