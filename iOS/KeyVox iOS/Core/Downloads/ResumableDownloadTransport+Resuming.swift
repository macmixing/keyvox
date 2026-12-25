import Foundation

extension ResumableDownloadTransport {
    /// Continues the interrupted download of an artifact when there is one, or starts it from the beginning.
    /// Returns nothing for a job that has been cancelled or replaced.
    func makeDownloadTask(
        for descriptor: ResumableDownloadTaskDescriptor,
        from remoteURL: URL,
        in session: URLSession
    ) -> URLSessionDownloadTask? {
        withLifecycleLock {
            guard isLiveJob(descriptor.jobID) else { return nil }
            // The artifact may have started over since its owner looked for a task.
            if let latestTask = latestTasksByKey[descriptor.key],
               latestTask.state == .running || latestTask.state == .suspended {
                return latestTask
            }
            let task = newDownloadTask(for: descriptor, from: remoteURL, in: session)
            latestTasksByKey[descriptor.key] = task
            return task
        }
    }

    private func newDownloadTask(
        for descriptor: ResumableDownloadTaskDescriptor,
        from remoteURL: URL,
        in session: URLSession
    ) -> URLSessionDownloadTask {
        if let resumeData = resumeDataStore.take(for: descriptor) {
            let task = session.downloadTask(withResumeData: resumeData)
            // Another address means other bytes, or a partial file that no longer exists.
            if task.originalRequest?.url == remoteURL {
                task.taskDescription = descriptor.resuming(true).encoded
                return task
            }
            task.cancel()
            resumeDataStore.removePartialFile(of: resumeData)
        }

        let task = session.downloadTask(with: remoteURL)
        task.taskDescription = descriptor.resuming(false).encoded
        return task
    }

    func storeResumeData(_ resumeData: Data, for descriptor: ResumableDownloadTaskDescriptor) {
        withLifecycleLock {
            guard isLiveJob(descriptor.jobID) else {
                resumeDataStore.removePartialFile(of: resumeData)
                return
            }
            resumeDataStore.store(resumeData, for: descriptor)
        }
    }

    func discardResumeData(where shouldDiscard: (ResumableDownloadTaskDescriptor) -> Bool) {
        withLifecycleLock {
            resumeDataStore.discard(where: shouldDiscard)
        }
    }

    /// A task cancelled by the app already gave its resume data to whoever cancelled it; one cancelled by the
    /// system, when the person closes the app, only has it here.
    func keepResumeData(from error: Error?, for descriptor: ResumableDownloadTaskDescriptor) {
        guard let error = error as NSError?,
              let resumeData = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data,
              error.code != NSURLErrorCancelled
                || error.userInfo[NSURLErrorBackgroundTaskCancelledReasonKey] != nil else {
            return
        }
        storeResumeData(resumeData, for: descriptor)
    }

    /// A resumed request goes straight to the address the first one was redirected to. That address can expire
    /// or disappear while the artifact itself is still available.
    func shouldStartOver(
        _ task: URLSessionTask,
        for descriptor: ResumableDownloadTaskDescriptor,
        error: Error?
    ) -> Bool {
        guard descriptor.isResuming else { return false }
        guard let error = error as NSError? else {
            return !Self.isSuccessful(task.response)
        }
        return error.domain == NSURLErrorDomain && [
            NSURLErrorCannotFindHost,
            NSURLErrorCannotConnectToHost,
            NSURLErrorDNSLookupFailed,
            NSURLErrorSecureConnectionFailed,
        ].contains(error.code)
    }

    func startOver(
        _ task: URLSessionTask,
        for descriptor: ResumableDownloadTaskDescriptor,
        in sessionKind: ResumableDownloadSessionKind
    ) {
        guard let remoteURL = task.originalRequest?.url else { return }
        withLifecycleLock {
            // A handoff away from this session schedules the artifact in the other one.
            let isBeingHandedOff = isTransitioning && appIsActive != (sessionKind == .foreground)
            let latestTask = latestTasksByKey[descriptor.key]
            guard isLiveJob(descriptor.jobID),
                  !isBeingHandedOff,
                  latestTask == nil || latestTask === task else { return }
            let freshTask = session(for: sessionKind).downloadTask(with: remoteURL)
            freshTask.taskDescription = descriptor.resuming(false).encoded
            latestTasksByKey[descriptor.key] = freshTask
            freshTask.resume()
        }
    }

    /// Whether the server sent only the part that was still missing.
    static func isContinuation(_ response: URLResponse?) -> Bool {
        (response as? HTTPURLResponse)?.statusCode == 206
    }

    static func isSuccessful(_ response: URLResponse?) -> Bool {
        guard let response = response as? HTTPURLResponse else { return true }
        return (200 ... 299).contains(response.statusCode)
    }
}
