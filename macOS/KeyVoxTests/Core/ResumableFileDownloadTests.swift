import CryptoKit
import Foundation
import XCTest
@testable import KeyVox

@MainActor
final class ResumableFileDownloadTests: XCTestCase {
    private let payload = Data((0..<4_096).map { UInt8(truncatingIfNeeded: $0) })
    private var directory: URL!
    private var requestedRanges: RequestedRanges!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ResumableFileDownloadTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        requestedRanges = RequestedRanges()
    }

    override func tearDown() async throws {
        MockURLProtocol.handler = nil
        try? FileManager.default.removeItem(at: directory)
    }

    func testContinuesAfterEarlierBytes() async throws {
        let file = makeFile()
        try payload.prefix(1_000).write(to: file.partialURL)
        respond { [payload] offset in (206, payload.dropFirst(offset ?? 0)) }
        let progress = ProgressRecorder()

        let url = try await download(file, progress: progress)

        XCTAssertEqual(try Data(contentsOf: url), payload)
        XCTAssertEqual(requestedRanges.offsets, [1_000])
        XCTAssertEqual(progress.writtenBytes.first, 1_000)
        XCTAssertEqual(progress.writtenBytes.last, Int64(payload.count))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.partialURL.path))
    }

    func testStartsOverWhenServerSendsTheWholeFile() async throws {
        let file = makeFile()
        try payload.prefix(1_000).write(to: file.partialURL)
        respond { [payload] _ in (200, payload) }

        let url = try await download(file)

        XCTAssertEqual(try Data(contentsOf: url), payload)
        XCTAssertEqual(requestedRanges.offsets, [1_000])
    }

    func testStartsOverInTheSameAttemptWhenContinuingIsRefused() async throws {
        let file = makeFile()
        try payload.prefix(1_000).write(to: file.partialURL)
        respond { [payload] offset in offset == nil ? (200, payload) : (403, Data([0x01])) }

        let url = try await download(file)

        XCTAssertEqual(try Data(contentsOf: url), payload)
        XCTAssertEqual(requestedRanges.offsets, [1_000, nil])
    }

    func testStartsOverInTheSameAttemptWhenJoinedBytesAreWrong() async throws {
        let file = makeFile()
        try Data(repeating: 0xFF, count: 1_000).write(to: file.partialURL)
        respond { [payload] offset in
            offset.map { (206, payload.dropFirst($0)) } ?? (200, payload)
        }

        let url = try await download(file)

        XCTAssertEqual(try Data(contentsOf: url), payload)
        XCTAssertEqual(requestedRanges.offsets, [1_000, nil])
    }

    func testFinishesWhenOnlyTheEndWasMissed() async throws {
        let file = makeFile()
        try payload.write(to: file.partialURL)
        respond { _ in (416, Data()) }

        let url = try await download(file)

        XCTAssertEqual(try Data(contentsOf: url), payload)
        XCTAssertEqual(requestedRanges.offsets.count, 1)
    }

    func testKeepsWhatADroppedConnectionDeliveredAndContinuesFromThere() async throws {
        try await assertContinuesARunningTransfer(
            interruptedBy: { _, server in server.disconnect() },
            failingWith: { $0 is URLError }
        )
    }

    func testCancellingARunningTransferKeepsItsBytesForTheNextAttempt() async throws {
        try await assertContinuesARunningTransfer(
            interruptedBy: { download, _ in download.cancel() },
            failingWith: { $0 is CancellationError }
        )
    }

    func testStartsOverWhenEarlierBytesAreLongerThanTheFile() async throws {
        let file = makeFile()
        try (payload + Data([0x01])).write(to: file.partialURL)
        respond { [payload] offset in offset == nil ? (200, payload) : (416, Data()) }

        let url = try await download(file)

        XCTAssertEqual(try Data(contentsOf: url), payload)
        XCTAssertEqual(requestedRanges.offsets, [payload.count + 1, nil])
    }

    func testStartsOverWhenServerContinuesFromTheWrongPlace() async throws {
        let file = makeFile()
        try payload.prefix(1_000).write(to: file.partialURL)
        respond { [payload] offset in (offset == nil ? 200 : 206, payload) }

        let url = try await download(file)

        XCTAssertEqual(try Data(contentsOf: url), payload)
        XCTAssertEqual(requestedRanges.offsets, [1_000, nil])
    }

    func testFailsAfterOneRestartWhenTheFileOnTheServerChanged() async throws {
        let file = makeFile()
        try payload.prefix(1_000).write(to: file.partialURL)
        let changedPayload = Data(payload.reversed())
        respond { offset in (offset == nil ? 200 : 206, changedPayload.dropFirst(offset ?? 0)) }

        await assertDownloadFails(file) { $0 is ResumableFileDownloadError }

        XCTAssertEqual(requestedRanges.offsets, [1_000, nil])
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.partialURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.destinationURL.path))
    }

    func testMissingNetworkFailsAndKeepsEarlierBytes() async throws {
        let file = makeFile()
        let earlierBytes = payload.prefix(1_000)
        try earlierBytes.write(to: file.partialURL)
        MockURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        await assertDownloadFails(file) { ($0 as? URLError)?.code == .notConnectedToInternet }

        XCTAssertEqual(try Data(contentsOf: file.partialURL), earlierBytes)
    }

    func testUnusablePartialFileIsRemovedSoTheNextAttemptWorks() async throws {
        let file = makeFile()
        try payload.prefix(1_000).write(to: file.partialURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: file.partialURL.path)
        respond { [payload] offset in (offset == nil ? 200 : 206, payload.dropFirst(offset ?? 0)) }

        await assertDownloadFails(file) { _ in true }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.partialURL.path))

        let url = try await download(file)

        XCTAssertEqual(try Data(contentsOf: url), payload)
    }

    func testServerErrorFailsAndKeepsEarlierBytes() async throws {
        let file = makeFile()
        let earlierBytes = payload.prefix(1_000)
        try earlierBytes.write(to: file.partialURL)
        respond { _ in (500, Data([0x01])) }

        await assertDownloadFails(file) { $0 is URLError }

        XCTAssertEqual(try Data(contentsOf: file.partialURL), earlierBytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.destinationURL.path))
    }

    func testWrongFileFailsAndLeavesNothingBehind() async throws {
        let file = makeFile()
        respond { _ in (200, Data([0x01])) }

        await assertDownloadFails(file) { $0 is ResumableFileDownloadError }

        XCTAssertFalse(FileManager.default.fileExists(atPath: file.partialURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.destinationURL.path))
    }

    func testCancelledDownloadReportsCancellationAndKeepsEarlierBytes() async throws {
        let file = makeFile()
        let earlierBytes = payload.prefix(1_000)
        try earlierBytes.write(to: file.partialURL)
        let session = makeMockSession()
        defer { session.invalidateAndCancel() }
        let download = ResumableFileDownload(file: file, session: session) { _, _ in }

        download.cancel()

        do {
            _ = try await withCheckedThrowingContinuation { continuation in
                download.start { continuation.resume(with: $0) }
            }
            XCTFail("A cancelled download must not finish")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(try Data(contentsOf: file.partialURL), earlierBytes)
    }

    private func makeFile() -> ResumableFile {
        makeFile(at: URL(string: "https://example.com/model.bin")!, containing: payload)
    }

    private func makeFile(at remoteURL: URL, containing payload: Data) -> ResumableFile {
        ResumableFile(
            remoteURL: remoteURL,
            destinationURL: directory.appendingPathComponent("model.bin"),
            expectedSHA256: SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        )
    }

    private func respond(with reply: @escaping (_ offset: Int?) -> (status: Int, body: Data)) {
        MockURLProtocol.handler = { [requestedRanges] request in
            let offset = request.value(forHTTPHeaderField: "Range")
                .flatMap { Int($0.filter(\.isNumber)) }
            requestedRanges?.append(offset)
            let (status, body) = reply(offset)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["Content-Length": "\(body.count)"]
            )!
            return (response, Data(body))
        }
    }

    private func download(
        _ file: ResumableFile,
        session: URLSession = makeMockSession(),
        progress: ProgressRecorder = ProgressRecorder()
    ) async throws -> URL {
        let download = ResumableFileDownload(file: file, session: session) { written, _ in
            progress.append(written)
        }
        return try await withCheckedThrowingContinuation { continuation in
            download.start { continuation.resume(with: $0) }
        }
    }

    private func assertContinuesARunningTransfer(
        interruptedBy interrupt: (ResumableFileDownload, InterruptingFileServer) -> Void,
        failingWith isExpected: (Error) -> Bool
    ) async throws {
        let payload = Data((0..<1_000_000).map { UInt8(truncatingIfNeeded: $0 / 7) })
        let server = try InterruptingFileServer(payload: payload, firstReplyByteCount: 400_000)
        defer { server.stop() }
        let file = makeFile(at: try await server.start(), containing: payload)
        let session = ResumableFileDownload.makeSession()
        defer { session.invalidateAndCancel() }
        // The system may drop bytes it has not handed over yet, so wait until some have arrived.
        let (arrivals, arrival) = AsyncStream.makeStream(of: Int64.self)
        let interrupted = ResumableFileDownload(file: file, session: session) { written, _ in
            if written > 0 { arrival.yield(written) }
        }
        let (results, result) = AsyncStream.makeStream(of: Result<URL, Error>.self)
        interrupted.start {
            result.yield($0)
            arrival.finish()
        }
        var arrivedBytes = arrivals.makeAsyncIterator()
        _ = await arrivedBytes.next()

        interrupt(interrupted, server)

        var outcome = results.makeAsyncIterator()
        guard case .failure(let error)? = await outcome.next() else {
            return XCTFail("The interrupted transfer must fail")
        }
        XCTAssertTrue(isExpected(error), "Unexpected error: \(error)")
        let keptBytes = try Data(contentsOf: file.partialURL)
        XCTAssertFalse(keptBytes.isEmpty)
        XCTAssertEqual(keptBytes, payload.prefix(keptBytes.count))

        let url = try await download(file, session: session)

        XCTAssertEqual(try Data(contentsOf: url), payload)
        XCTAssertEqual(server.requestedOffsets, [nil, keptBytes.count])
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.partialURL.path))
    }

    private func assertDownloadFails(
        _ file: ResumableFile,
        session: URLSession = makeMockSession(),
        with isExpected: (Error) -> Bool
    ) async {
        do {
            _ = try await download(file, session: session)
            XCTFail("The download must fail")
        } catch {
            XCTAssertTrue(isExpected(error), "Unexpected error: \(error)")
        }
    }
}

private nonisolated final class RequestedRanges: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int?] = []

    var offsets: [Int?] { lock.withLock { storage } }

    func append(_ offset: Int?) {
        lock.withLock { storage.append(offset) }
    }
}

private nonisolated final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int64] = []

    var writtenBytes: [Int64] { lock.withLock { storage } }

    func append(_ bytes: Int64) {
        lock.withLock { storage.append(bytes) }
    }
}
