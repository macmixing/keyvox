import Foundation

protocol ModelDownloadTasking {
    var taskIdentifier: Int { get }
    func resume()
}

protocol ModelDownloadSessioning {
    func downloadTask(for file: ResumableFile) -> ModelDownloadTasking
    /// Stops every task that is still running and ends the session.
    func cancel()
}

final class ResumableModelDownloadTask: ModelDownloadTasking {
    let taskIdentifier: Int
    private let download: ResumableFileDownload
    private let delegate: DownloadDelegate

    init(taskIdentifier: Int, download: ResumableFileDownload, delegate: DownloadDelegate) {
        self.taskIdentifier = taskIdentifier
        self.download = download
        self.delegate = delegate
    }

    func resume() {
        download.start { [taskIdentifier, delegate] result in
            delegate.downloadTask(taskIdentifier, didFinishWith: result)
        }
    }
}

final class ResumableModelDownloadSession: ModelDownloadSessioning {
    private let session = ResumableFileDownload.makeSession()
    private let delegate: DownloadDelegate
    private var downloads: [ResumableFileDownload] = []

    init(delegate: DownloadDelegate) {
        self.delegate = delegate
    }

    func downloadTask(for file: ResumableFile) -> ModelDownloadTasking {
        let taskIdentifier = downloads.count + 1
        let download = ResumableFileDownload(file: file, session: session) { [delegate] written, total in
            delegate.downloadTask(taskIdentifier, didWrite: written, of: total)
        }
        downloads.append(download)
        return ResumableModelDownloadTask(taskIdentifier: taskIdentifier, download: download, delegate: delegate)
    }

    func cancel() {
        downloads.forEach { $0.cancel() }
        session.invalidateAndCancel()
    }
}

nonisolated final class DownloadDelegate: @unchecked Sendable {
    private weak var downloader: ModelDownloader?

    init(downloader: ModelDownloader) {
        self.downloader = downloader
    }

    func downloadTask(_ taskIdentifier: Int, didWrite written: Int64, of total: Int64) {
        downloader?.updateTaskProgress(id: taskIdentifier, written: written, total: total)
    }

    func downloadTask(_ taskIdentifier: Int, didFinishWith result: Result<URL, Error>) {
        switch result {
        case .success:
            downloader?.handleDownloadCompletion(taskIdentifier: taskIdentifier)
        case .failure(let error):
            guard !(error is CancellationError) else { return }
            downloader?.handleDownloadFailure(taskIdentifier: taskIdentifier, error: error)
        }
    }
}
