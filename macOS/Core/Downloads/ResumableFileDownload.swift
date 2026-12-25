import Foundation
import KeyVoxModels

nonisolated struct ResumableFile: Equatable, Sendable {
    let remoteURL: URL
    let destinationURL: URL
    let expectedSHA256: String

    /// Bytes gather here until the file is whole.
    var partialURL: URL {
        destinationURL.appendingPathExtension("partial")
    }
}

nonisolated enum ResumableFileDownloadError: Error {
    case checksumMismatch
}

/// Downloads one file and continues after the bytes an interrupted attempt left behind.
/// Only a file with the expected checksum ever reaches the destination.
nonisolated final class ResumableFileDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    typealias ProgressHandler = @Sendable (_ writtenBytes: Int64, _ totalBytes: Int64) -> Void
    typealias CompletionHandler = @Sendable (Result<URL, Error>) -> Void

    private let file: ResumableFile
    private let session: URLSession
    private let progress: ProgressHandler

    /// Guards everything below, so nothing touches the file once `cancel()` returns.
    private let lock = NSLock()
    private var completion: CompletionHandler?
    private var task: URLSessionDataTask?
    private var fileHandle: FileHandle?
    private var requestedOffset: Int64 = 0
    private var writtenBytes: Int64 = 0
    private var totalBytes: Int64 = NSURLSessionTransferSizeUnknown
    private var keepsEarlierBytes = false
    private var failure: Error?
    private var hasFinished = false

    init(
        file: ResumableFile,
        session: URLSession,
        progress: @escaping ProgressHandler
    ) {
        self.file = file
        self.session = session
        self.progress = progress
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

    func start(completion: @escaping CompletionHandler) {
        lock.withLock {
            guard !hasFinished else {
                completion(.failure(CancellationError()))
                return
            }
            self.completion = completion

            let earlierBytes = Self.fileSize(at: file.partialURL)
            if earlierBytes > 0 {
                progress(earlierBytes, NSURLSessionTransferSizeUnknown)
            }
            request(from: earlierBytes)
        }
    }

    /// Stops the download and leaves its bytes in place for the next attempt.
    func cancel() {
        lock.withLock {
            finish(.failure(CancellationError()))
            task?.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        let disposition: URLSession.ResponseDisposition = lock.withLock {
            guard !hasFinished else { return .cancel }
            do {
                try accept(response)
                return .allow
            } catch {
                failure = error
                return .cancel
            }
        }
        completionHandler(disposition)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.withLock {
            guard !hasFinished, failure == nil, let fileHandle else { return }
            do {
                try fileHandle.write(contentsOf: data)
                writtenBytes += Int64(data.count)
                progress(writtenBytes, totalBytes)
            } catch {
                failure = error
                dataTask.cancel()
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let isComplete: Bool = lock.withLock {
            guard !hasFinished else { return false }
            closeFile()

            guard let error = failure ?? error else { return true }
            if failure is RejectedResponse {
                if requestedOffset > 0 {
                    // The server may only be refusing to continue, so ask for the whole file.
                    // Earlier bytes stay until it agrees to send one.
                    request(from: 0)
                } else {
                    finish(.failure(URLError(.badServerResponse)))
                }
            } else if failure != nil {
                discardPartialFile(andFailWith: error)
            } else {
                finish(.failure(error))
            }
            return false
        }

        if isComplete {
            verify()
        }
    }

    private func request(from offset: Int64) {
        requestedOffset = offset
        keepsEarlierBytes = false
        failure = nil

        var request = URLRequest(url: file.remoteURL)
        // Positions in a compressed reply would not match positions in the file.
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        if offset > 0 {
            request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range")
        }

        let task = session.dataTask(with: request)
        task.delegate = self
        self.task = task
        task.resume()
    }

    private func accept(_ response: URLResponse) throws {
        let status = (response as? HTTPURLResponse)?.statusCode
        switch status {
        case 206 where requestedOffset > 0:
            keepsEarlierBytes = true
        case 416 where requestedOffset > 0:
            // Nothing is left to send. The checksum decides whether the file is whole.
            keepsEarlierBytes = true
            return
        case .some(200...299):
            break
        default:
            throw RejectedResponse()
        }

        writtenBytes = keepsEarlierBytes ? requestedOffset : 0
        totalBytes = response.expectedContentLength >= 0
            ? writtenBytes + response.expectedContentLength
            : NSURLSessionTransferSizeUnknown

        try openFile(at: writtenBytes)
        progress(writtenBytes, totalBytes)
    }

    private func verify() {
        let isIntact = Result {
            try ModelFileIntegrity.sha256Hex(forFileAt: file.partialURL).lowercased() == file.expectedSHA256.lowercased()
        }

        lock.withLock {
            guard !hasFinished else { return }
            do {
                if try isIntact.get() {
                    try Self.removeFile(at: file.destinationURL)
                    try FileManager.default.moveItem(at: file.partialURL, to: file.destinationURL)
                    finish(.success(file.destinationURL))
                    return
                }

                try Self.removeFile(at: file.partialURL)
                if keepsEarlierBytes {
                    request(from: 0)
                } else {
                    finish(.failure(ResumableFileDownloadError.checksumMismatch))
                }
            } catch {
                discardPartialFile(andFailWith: error)
            }
        }
    }

    /// The file could not be written or read. Keeping it would leave a full disk full
    /// and could fail every later attempt the same way.
    private func discardPartialFile(andFailWith error: Error) {
        try? Self.removeFile(at: file.partialURL)
        finish(.failure(error))
    }

    private func finish(_ result: Result<URL, Error>) {
        guard !hasFinished else { return }
        hasFinished = true
        closeFile()
        completion?(result)
        completion = nil
    }

    private func openFile(at offset: Int64) throws {
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: file.partialURL.path) {
            try fileManager.createDirectory(
                at: file.partialURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data().write(to: file.partialURL)
        }

        let handle = try FileHandle(forWritingTo: file.partialURL)
        fileHandle = handle
        try handle.truncate(atOffset: UInt64(offset))
    }

    private func closeFile() {
        try? fileHandle?.close()
        fileHandle = nil
    }

    private static func removeFile(at url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private static func fileSize(at url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    private struct RejectedResponse: Error {}
}
