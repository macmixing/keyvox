import Foundation

/// The last progress saved for one artifact's running task. Later progress of the same task that it still covers
/// needs no read or write of the saved job.
struct ModelBackgroundDownloadProgressCheckpoint: Sendable {
    let jobID: UUID
    let taskIdentifier: Int
    var completedBytes: Int64
    let jobExpectedBytes: Int64

    func covers(jobID: UUID, taskIdentifier: Int, completedBytes: Int64) -> Bool {
        guard jobID == self.jobID, taskIdentifier == self.taskIdentifier, jobExpectedBytes > 0 else {
            return false
        }

        return !ResumableDownloadProgressStep.isReached(
            from: Double(self.completedBytes) / Double(jobExpectedBytes),
            to: Double(completedBytes) / Double(jobExpectedBytes)
        )
    }
}
