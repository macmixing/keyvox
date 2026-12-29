import Foundation

extension ResumableDownloadTransport {
    /// Makes this the only job that may have tasks. Families call it before they first suspend, so that a
    /// cancellation arriving while they prepare is not undone.
    func startJob(_ jobID: UUID) {
        withLifecycleLock {
            isLiveJob = { $0 == jobID }
        }
    }

    func cancelAllTasks() async {
        let backgroundTasks = await downloadTasks(in: .background)
        let foregroundTasks = await downloadTasks(in: .foreground)
        abandonAllJobs()
        for task in takeAbandonedTasks(among: backgroundTasks + foregroundTasks) {
            if let resumeData = await cancelProducingResumeData(task) {
                resumeDataStore.removePartialFile(of: resumeData)
            }
        }
    }

    func cancelAllTasksWithoutWaiting() {
        abandonAllJobs()
        cancelAbandonedTasks(among: [])
        for kind in [ResumableDownloadSessionKind.background, .foreground] {
            session(for: kind).getAllTasks { [self] tasks in
                cancelAbandonedTasks(among: tasks.compactMap { $0 as? URLSessionDownloadTask })
            }
        }
    }

    /// Cancels the tasks of every job that is no longer live and removes what they received.
    func cancelAbandonedTasks(among listedTasks: [URLSessionDownloadTask]) {
        let resumeDataStore = resumeDataStore
        for task in takeAbandonedTasks(among: listedTasks) {
            task.cancel { resumeData in
                resumeData.map(resumeDataStore.removePartialFile(of:))
            }
        }
    }

    /// Forgets every job that is no longer live. A task created after the given ones were listed is found among
    /// the latest tasks.
    private func takeAbandonedTasks(among listedTasks: [URLSessionDownloadTask]) -> Set<URLSessionDownloadTask> {
        withLifecycleLock {
            let isAbandoned = { [self] (task: URLSessionDownloadTask) in
                taskDescriptor(for: task).map { !isLiveJob($0.jobID) } ?? true
            }
            let abandonedTasks = (listedTasks + latestTasksByKey.values).filter(isAbandoned)
            latestTasksByKey = latestTasksByKey.filter { !isAbandoned($0.value) }
            resumeDataStore.discard { !isLiveJob($0.jobID) }
            return Set(abandonedTasks)
        }
    }

    private func abandonAllJobs() {
        withLifecycleLock {
            isLiveJob = { _ in false }
        }
    }
}
