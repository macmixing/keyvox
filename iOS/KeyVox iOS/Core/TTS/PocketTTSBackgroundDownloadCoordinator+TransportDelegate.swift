import Foundation

extension PocketTTSBackgroundDownloadCoordinator {
    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didStartFromBeginning descriptor: ResumableDownloadTaskDescriptor,
        totalBytesWritten: Int64
    ) {
        guard let job = loadJob(), job.id == descriptor.jobID,
              job.artifactState(for: descriptor.artifactID).completedBytes > totalBytesWritten else {
            return
        }
        updateArtifact(for: descriptor) { state, _ in
            state.completedBytes = totalBytesWritten
        }
    }

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didWriteDataFor descriptor: ResumableDownloadTaskDescriptor,
        taskIdentifier: Int,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        updateDownloadProgress(
            for: descriptor,
            taskIdentifier: taskIdentifier,
            totalBytesWritten: totalBytesWritten,
            totalBytesExpectedToWrite: totalBytesExpectedToWrite
        )
    }

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didFinishDownloading descriptor: ResumableDownloadTaskDescriptor,
        to location: URL,
        response: URLResponse?
    ) {
        guard let job = loadJob(), job.id == descriptor.jobID else { return }

        do {
            guard let response = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            guard 200 ..< 300 ~= response.statusCode else {
                if response.statusCode == 429 {
                    markArtifactWaitingForRateLimitRetry(for: descriptor, response: response)
                    return
                }
                throw NSError(
                    domain: "PocketTTSBackgroundDownloadCoordinator",
                    code: response.statusCode,
                    userInfo: [
                        NSLocalizedDescriptionKey: String(localized: "Speak download failed with HTTP \(response.statusCode) for \(descriptor.artifactID).", comment: "Error shown when a KeyVox Speak download fails. Speak is a brand name and stays in English. The first placeholder is the HTTP status code and the second is the file being downloaded."),
                    ]
                )
            }
            let stagingRootURL = try stagingRootProvider(job.target)
            let destinationURL = try stagedArtifactURL(
                stagingRootURL: stagingRootURL,
                relativePath: descriptor.artifactID
            )
            try fileManager.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.moveItem(at: location, to: destinationURL)
            if ResumableDownloadTransport.isContinuation(response) {
                updateLoadedJob { $0.redownloadsWhenDamaged = $0.redownloadsWhenDamaged ?? true }
            }
            let fileSize = (try fileManager.attributesOfItem(atPath: destinationURL.path)[.size] as? NSNumber)?.int64Value ?? 0
            updateArtifact(for: descriptor) { state, _ in
                state.phase = .downloaded
                state.taskIdentifier = nil
                state.completedBytes = fileSize
                state.expectedBytes = max(state.expectedBytes ?? 0, fileSize)
                state.retryNotBefore = nil
                state.errorMessage = nil
                state.updatedAt = .now
            }
        } catch {
            markArtifactFailed(for: descriptor, error: error)
        }
    }

    func resumableDownloadTransport(
        _ transport: ResumableDownloadTransport,
        didComplete descriptor: ResumableDownloadTaskDescriptor,
        in sessionKind: ResumableDownloadSessionKind,
        error: Error?
    ) {
        guard let error else {
            if sessionKind == .foreground {
                resumeForegroundDownloadIfNeeded(for: descriptor.jobID)
            } else {
                retryRateLimitedArtifactIfNeeded(for: descriptor)
            }
            return
        }
        let nsError = error as NSError
        guard !(nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled) else { return }
        markArtifactFailed(for: descriptor, error: error)
    }

}
