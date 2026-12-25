import Foundation

enum ResumableDownloadSessionKind: Sendable, Equatable {
    case foreground
    case background
}

protocol ResumableDownloadTransportDelegate: AnyObject {
    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        prepareDownloadsFor sessionKind: ResumableDownloadSessionKind
    ) async

    /// The artifact's bytes are arriving from its start, so any recorded before no longer count.
    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didStartFromBeginning descriptor: ResumableDownloadTaskDescriptor,
        totalBytesWritten: Int64
    )

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didWriteDataFor descriptor: ResumableDownloadTaskDescriptor,
        taskIdentifier: Int,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    )

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didFinishDownloading descriptor: ResumableDownloadTaskDescriptor,
        to location: URL,
        response: URLResponse?
    )

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didComplete descriptor: ResumableDownloadTaskDescriptor,
        in sessionKind: ResumableDownloadSessionKind,
        error: Error?
    )
}

final class ResumableDownloadTransport: NSObject {
    private let sessionIdentifier: String
    private let sharedContainerIdentifier: String
    private let foregroundConfiguration: URLSessionConfiguration
    private let lifecycleLock = NSLock()
    private let completionHandlerLock = NSLock()
    private let sessionLock = NSLock()

    let resumeDataStore: ResumableDownloadResumeDataStore
    weak var delegate: ResumableDownloadTransportDelegate?
    var appIsActive = false
    var isTransitioning = false
    var lifecycleStabilityWaiters: [CheckedContinuation<Void, Never>] = []
    var latestTasksByKey: [String: URLSessionDownloadTask] = [:]
    private var backgroundSessionCompletionHandler: (() -> Void)?

    private var storedBackgroundSession: URLSession?
    private var storedForegroundSession: URLSession?

    init(
        sessionIdentifier: String,
        sharedContainerIdentifier: String,
        foregroundConfiguration: URLSessionConfiguration = .default,
        resumeDataStore: ResumableDownloadResumeDataStore,
        delegate: ResumableDownloadTransportDelegate?
    ) {
        self.sessionIdentifier = sessionIdentifier
        self.sharedContainerIdentifier = sharedContainerIdentifier
        self.foregroundConfiguration = foregroundConfiguration
        self.resumeDataStore = resumeDataStore
        self.delegate = delegate
        super.init()
    }

    func registerBackgroundSessionCompletionHandler(_ completionHandler: @escaping () -> Void) {
        completionHandlerLock.lock()
        backgroundSessionCompletionHandler = completionHandler
        completionHandlerLock.unlock()
        _ = session(for: .background)
    }

    func session(for kind: ResumableDownloadSessionKind) -> URLSession {
        switch kind {
        case .foreground:
            sessionLock.lock()
            defer { sessionLock.unlock() }
            if let storedForegroundSession {
                return storedForegroundSession
            }
            let session = URLSession(configuration: foregroundConfiguration, delegate: self, delegateQueue: nil)
            storedForegroundSession = session
            return session
        case .background:
            sessionLock.lock()
            defer { sessionLock.unlock() }
            if let storedBackgroundSession {
                return storedBackgroundSession
            }
            let configuration = URLSessionConfiguration.background(withIdentifier: sessionIdentifier)
            configuration.sharedContainerIdentifier = sharedContainerIdentifier
            configuration.sessionSendsLaunchEvents = true
            configuration.waitsForConnectivity = true
            configuration.isDiscretionary = false
            let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
            storedBackgroundSession = session
            return session
        }
    }

    func downloadTasks(in kind: ResumableDownloadSessionKind) async -> [URLSessionDownloadTask] {
        await withCheckedContinuation { continuation in
            session(for: kind).getAllTasks { tasks in
                continuation.resume(
                    returning: tasks.compactMap { task in
                        guard task.state != .completed else { return nil }
                        return task as? URLSessionDownloadTask
                    }
                )
            }
        }
    }

    func deduplicatedTasksByArtifactID(
        from tasks: [URLSessionDownloadTask],
        jobID: UUID
    ) -> [String: URLSessionDownloadTask] {
        var result: [String: URLSessionDownloadTask] = [:]
        for task in tasks {
            guard let descriptor = taskDescriptor(for: task), descriptor.jobID == jobID else { continue }
            if result[descriptor.artifactID] == nil {
                result[descriptor.artifactID] = task
            } else {
                task.cancel()
            }
        }
        return result
    }

    func taskDescriptor(for task: URLSessionTask) -> ResumableDownloadTaskDescriptor? {
        task.taskDescription.flatMap(ResumableDownloadTaskDescriptor.init(encoded:))
    }

    func shouldUseBackgroundSession(
        jobID: UUID,
        existingBackgroundTasks: [URLSessionDownloadTask]
    ) -> Bool {
        if existingBackgroundTasks.contains(where: { taskDescriptor(for: $0)?.jobID == jobID }) {
            return true
        }

        return withLifecycleLock {
            !appIsActive || isTransitioning
        }
    }

    func isReadyForForegroundScheduling() -> Bool {
        withLifecycleLock {
            appIsActive && !isTransitioning
        }
    }

    func cancelAllTasks() async {
        let backgroundTasks = await downloadTasks(in: .background)
        let foregroundTasks = await downloadTasks(in: .foreground)
        (backgroundTasks + foregroundTasks).forEach(cancelDiscardingPartialFile)
        discardResumeData { _ in true }
    }

    func cancelAllTasksWithoutWaiting() {
        for kind in [ResumableDownloadSessionKind.background, .foreground] {
            session(for: kind).getAllTasks { [self] tasks in
                tasks.compactMap { $0 as? URLSessionDownloadTask }.forEach(cancelDiscardingPartialFile)
            }
        }
        discardResumeData { _ in true }
    }

    func finishBackgroundSessionEventsIfNeeded() {
        completionHandlerLock.lock()
        let completionHandler = backgroundSessionCompletionHandler
        backgroundSessionCompletionHandler = nil
        completionHandlerLock.unlock()
        completionHandler?()
    }

    func withLifecycleLock<T>(_ operation: () -> T) -> T {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        return operation()
    }
}
