import Foundation

/// The progress of a job's running tasks since the job was last saved, kept in memory so that it can be shown as it
/// arrives while the saved job is rewritten only once it has moved a whole step.
struct ModelBackgroundLiveDownloadProgress: Sendable {
    private struct Artifact {
        let runningTaskIdentifier: Int?
        var completedBytes: Int64
        var expectedBytes: Int64

        var countedBytes: Int64 {
            min(completedBytes, expectedBytes)
        }
    }

    let jobID: UUID
    let modelID: DictationModelID
    private(set) var fraction: Double
    private let savedFraction: Double
    private var artifactsByRelativePath: [String: Artifact] = [:]
    private var countedBytes: Int64 = 0
    private var expectedBytes: Int64 = 0

    init(savedJob job: ModelBackgroundDownloadJob) {
        jobID = job.id
        modelID = job.modelID
        savedFraction = job.downloadProgressFraction
        fraction = savedFraction

        for artifact in DictationModelCatalog.descriptor(for: job.modelID).artifacts {
            let state = job.artifactState(for: artifact.relativePath)
            let isRunning = state.isActive && state.errorMessage == nil
            let progress = Artifact(
                runningTaskIdentifier: isRunning ? state.taskIdentifier : nil,
                completedBytes: state.completedBytes,
                expectedBytes: max(state.expectedBytes ?? artifact.progressTotalBytes, artifact.progressTotalBytes)
            )
            artifactsByRelativePath[artifact.relativePath] = progress
            countedBytes += progress.countedBytes
            expectedBytes += progress.expectedBytes
        }
    }

    var hasMovedAWholeStep: Bool {
        ResumableDownloadProgressStep.isReached(from: savedFraction, to: fraction)
    }

    /// Returns false when the job was not saved with this task running, which makes the progress a change of state.
    mutating func record(
        for descriptor: ResumableDownloadTaskDescriptor,
        taskIdentifier: Int,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) -> Bool {
        guard descriptor.jobID == jobID,
              var artifact = artifactsByRelativePath[descriptor.artifactID],
              artifact.runningTaskIdentifier == taskIdentifier else {
            return false
        }

        countedBytes -= artifact.countedBytes
        expectedBytes -= artifact.expectedBytes
        artifact.completedBytes = max(artifact.completedBytes, totalBytesWritten)
        artifact.expectedBytes = max(artifact.expectedBytes, totalBytesExpectedToWrite)
        countedBytes += artifact.countedBytes
        expectedBytes += artifact.expectedBytes
        artifactsByRelativePath[descriptor.artifactID] = artifact

        if expectedBytes > 0 {
            fraction = max(fraction, min(max(Double(countedBytes) / Double(expectedBytes), 0), 1))
        }
        return true
    }

    /// Brings a job read from disk up to the progress heard since it was saved.
    func apply(to job: inout ModelBackgroundDownloadJob) {
        guard job.id == jobID else { return }

        for (relativePath, artifact) in artifactsByRelativePath where artifact.runningTaskIdentifier != nil {
            var state = job.artifactState(for: relativePath)
            state.completedBytes = max(state.completedBytes, artifact.completedBytes)
            state.expectedBytes = max(state.expectedBytes ?? 0, artifact.expectedBytes)
            job.artifactStatesByRelativePath[relativePath] = state
        }
        job.highestObservedDownloadProgressFraction = max(job.highestObservedDownloadProgressFraction, fraction)
    }
}
