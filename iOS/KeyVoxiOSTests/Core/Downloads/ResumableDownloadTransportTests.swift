import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
@Suite(.serialized)
struct ResumableDownloadTransportTests {
    @Test func descriptorKeepsWhetherItsTaskIsResuming() throws {
        let descriptor = ResumableDownloadTaskDescriptor(jobID: UUID(), artifactID: "folder/artifact.bin")

        for isResuming in [false, true] {
            let decoded = try #require(
                ResumableDownloadTaskDescriptor(encoded: descriptor.resuming(isResuming).encoded)
            )
            #expect(decoded.jobID == descriptor.jobID)
            #expect(decoded.artifactID == descriptor.artifactID)
            #expect(decoded.isResuming == isResuming)
        }
    }

    @Test func refusedResumeStartsOverWithoutReachingItsOwner() async throws {
        let events = await events(isResuming: true, statusCodes: [403, 200])

        #expect(events == [.finished(statusCode: 200), .completed])
    }

    @Test func refusedFreshDownloadIsReportedToItsOwner() async throws {
        let events = await events(isResuming: false, statusCodes: [403, 200])

        #expect(events == [.finished(statusCode: 403), .completed])
    }

    @Test func refusedResumeStartsOverOnlyOnce() async throws {
        let events = await events(isResuming: true, statusCodes: [403, 403, 200])

        #expect(events == [.finished(statusCode: 403), .completed])
    }

    @Test func artifactHasOneTaskHoweverItsRestartAndItsOwnerOverlap() {
        let transport = makeTransport(delegate: nil)
        let session = transport.session(for: .foreground)
        defer { session.invalidateAndCancel() }
        let descriptor = ResumableDownloadTaskDescriptor(jobID: UUID(), artifactID: "artifact.bin")
        let url = ScriptedDownloadURLProtocol.url
        let refusedTask = session.downloadTask(with: url)

        let ownersTask = transport.makeDownloadTask(for: descriptor, from: url, in: session)
        transport.startOver(refusedTask, for: descriptor.resuming(true), in: .foreground)

        #expect(transport.makeDownloadTask(for: descriptor, from: url, in: session) === ownersTask)
    }

    /// What the owner hears about one download whose requests are answered with these status codes in turn.
    private func events(isResuming: Bool, statusCodes: [Int]) async -> [TransportOwner.Event] {
        ScriptedDownloadURLProtocol.script.set(statusCodes)
        let owner = TransportOwner()
        let transport = makeTransport(delegate: owner)

        return await withCheckedContinuation { continuation in
            owner.didComplete = { continuation.resume(returning: $0) }
            let task = transport.session(for: .foreground)
                .downloadTask(with: ScriptedDownloadURLProtocol.url)
            task.taskDescription = ResumableDownloadTaskDescriptor(
                jobID: UUID(),
                artifactID: "artifact.bin",
                isResuming: isResuming
            ).encoded
            task.resume()
        }
    }

    private func makeTransport(delegate: ResumableDownloadTransportDelegate?) -> ResumableDownloadTransport {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScriptedDownloadURLProtocol.self]
        return ResumableDownloadTransport(
            sessionIdentifier: UUID().uuidString,
            sharedContainerIdentifier: SharedPaths.appGroupID,
            foregroundConfiguration: configuration,
            resumeDataStore: ResumableDownloadResumeDataStore(fileManager: .default, jobURLProvider: { nil }),
            delegate: delegate
        )
    }
}

private final class TransportOwner: ResumableDownloadTransportDelegate {
    enum Event: Equatable {
        case finished(statusCode: Int?)
        case completed
        case failed
    }

    var didComplete: (([Event]) -> Void)?
    private var events: [Event] = []

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        prepareDownloadsFor sessionKind: ResumableDownloadSessionKind
    ) async {}

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didStartFromBeginning descriptor: ResumableDownloadTaskDescriptor,
        totalBytesWritten: Int64
    ) {}

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didWriteDataFor descriptor: ResumableDownloadTaskDescriptor,
        taskIdentifier: Int,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {}

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didFinishDownloading descriptor: ResumableDownloadTaskDescriptor,
        to location: URL,
        response: URLResponse?
    ) {
        events.append(.finished(statusCode: (response as? HTTPURLResponse)?.statusCode))
    }

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didComplete descriptor: ResumableDownloadTaskDescriptor,
        in sessionKind: ResumableDownloadSessionKind,
        error: Error?
    ) {
        events.append(error == nil ? .completed : .failed)
        didComplete?(events)
        didComplete = nil
    }
}

private final class ScriptedDownloadURLProtocol: URLProtocol {
    final class Script: @unchecked Sendable {
        private let lock = NSLock()
        private var statusCodes: [Int] = []

        func set(_ statusCodes: [Int]) {
            lock.withLock { self.statusCodes = statusCodes }
        }

        func next() -> Int? {
            lock.withLock { statusCodes.isEmpty ? nil : statusCodes.removeFirst() }
        }
    }

    static let url = URL(string: "https://scripted-download.invalid/artifact.bin")!
    static let script = Script()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url == url
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url,
              let statusCode = Self.script.next(),
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: statusCode,
                  httpVersion: nil,
                  headerFields: nil
              ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data([1]))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
