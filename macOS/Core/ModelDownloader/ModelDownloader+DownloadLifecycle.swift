import Foundation

extension ModelDownloader {
    nonisolated func handleDownloadCompletion(taskIdentifier: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let activeDownload = self.activeDownload else { return }
            guard self.taskTokensByID[taskIdentifier] == activeDownload.token else { return }

            self.completedTaskIDs.insert(taskIdentifier)

            if var current = self.taskProgress[taskIdentifier] {
                current.written = max(current.total, current.written)
                self.taskProgress[taskIdentifier] = current
            }

            self.calculateTotalProgress(for: activeDownload.modelID)
            self.debugLog(
                "Completed \(self.completedTaskIDs.count)/\(self.artifactsByTaskID.count) artifacts for \(activeDownload.modelID.rawValue)"
            )
            self.finalizeInstallIfAllArtifactsAreStaged()
        }
    }

    var hasStagedAllArtifacts: Bool {
        completedTaskIDs.count == artifactsByTaskID.count
    }

    func finalizeInstallIfAllArtifactsAreStaged() {
        guard let completedDownload = activeDownload, hasStagedAllArtifacts else { return }

        let appSupportRootURL = modelLocator.appSupportRootURL
        let modelURL = modelURL
        let coreMLModelDirURL = coreMLModelDirURL
        let coreMLZipURL = coreMLZipURL
        let minGGMLBytes = minGGMLBytes
        debugLog("Finalizing install for \(completedDownload.modelID.rawValue)")
        updateInstallPhase(.verifying, for: completedDownload.modelID)

        Task { [weak self] in
            guard let self else { return }

            do {
                try await Self.finalizeDownloadedModel(
                    completedDownload,
                    appSupportRootURL: appSupportRootURL,
                    modelURL: modelURL,
                    coreMLModelDirURL: coreMLModelDirURL,
                    coreMLZipURL: coreMLZipURL,
                    minGGMLBytes: minGGMLBytes,
                    onInstallPhase: { [weak self] phase in
                        self?.updateInstallPhase(phase, for: completedDownload.modelID)
                    }
                )
                guard self.activeDownload?.token == completedDownload.token else { return }
                self.completeSuccessfulDownload(for: completedDownload.modelID)
            } catch {
                guard self.activeDownload?.token == completedDownload.token else { return }
                self.debugLog("Finalization failed for \(completedDownload.modelID.rawValue): \(error)")
                self.failActiveDownload(
                    for: completedDownload.modelID,
                    message: Self.userFacingErrorMessage(for: error)
                )
            }
        }
    }

    nonisolated func updateTaskProgress(id: Int, written: Int64, total: Int64) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let activeDownload = self.activeDownload else { return }
            guard self.taskTokensByID[id] == activeDownload.token else { return }
            let previousTotal = self.taskProgress[id]?.total ?? 0
            let normalizedTotal = total > 0 ? total : max(previousTotal, 1)
            let normalizedWritten = max(written, 0)
            self.taskProgress[id] = (normalizedWritten, normalizedTotal)

            if total <= 0 {
                self.debugLog(
                    "Task \(id) reported unknown total bytes for \(activeDownload.modelID.rawValue); keeping fallback total \(normalizedTotal)"
                )
            }

            self.calculateTotalProgress(for: activeDownload.modelID)
        }
    }

    nonisolated func handleDownloadFailure(taskIdentifier: Int, error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.debugLog("Download failed for task \(taskIdentifier): \(error)")
            guard let activeDownload = self.activeDownload else { return }
            guard self.taskTokensByID[taskIdentifier] == activeDownload.token else { return }
            self.failActiveDownload(
                for: activeDownload.modelID,
                message: Self.userFacingErrorMessage(for: error),
                keepsStagedFiles: true
            )
        }
    }

    func calculateTotalProgress(for modelID: DictationModelID) {
        guard let activeDownload, activeDownload.modelID == modelID else { return }

        let totalWritten = taskProgress.values.map { $0.written }.reduce(activeDownload.stagedProgressBytes, +)
        let totalExpected = taskProgress.values.map { $0.total }.reduce(activeDownload.stagedProgressBytes, +)
        let newProgress: Double

        if totalExpected > 0 {
            newProgress = Double(totalWritten) / Double(totalExpected)
        } else {
            newProgress = 0
        }

        var state = state(for: modelID)
        let clampedProgress = min(max(newProgress, 0), 1)

        state.progress = min(clampedProgress, 0.99)

        updateDownloadState(state, for: modelID)
        syncLegacyWhisperState()
    }

    private static func finalizeDownloadedModel(
        _ activeDownload: ActiveDownload,
        appSupportRootURL: URL,
        modelURL: URL,
        coreMLModelDirURL: URL,
        coreMLZipURL: URL,
        minGGMLBytes: Int64,
        onInstallPhase: @escaping (DictationModelInstallPhase) -> Void
    ) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let fileManager = FileManager.default
                    let modelLocator = InstalledDictationModelLocator(
                        fileManager: fileManager,
                        appSupportRootURL: appSupportRootURL
                    )

                    switch activeDownload.descriptor.installLayout {
                    case .legacyWhisperBase:
                        try Self.installStagedWhisperModel(
                            stagingRootURL: modelLocator.stagingRootURL(for: activeDownload.modelID),
                            modelURL: modelURL,
                            coreMLModelDirURL: coreMLModelDirURL,
                            coreMLZipURL: coreMLZipURL,
                            fileManager: fileManager
                        )
                        guard Self.validateWhisperModelFiles(
                            fileManager: fileManager,
                            modelURL: modelURL,
                            coreMLZipURL: coreMLZipURL,
                            minGGMLBytes: minGGMLBytes
                        ) else {
                            throw NSError(domain: "ModelDownloader", code: 1003)
                        }
                    case .subdirectory:
                        try Self.finalizeStrictManifestModel(
                            activeDownload,
                            fileManager: fileManager,
                            modelLocator: modelLocator,
                            onInstallPhase: onInstallPhase
                        )
                    }

                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// The weights move last because their presence marks Whisper as installed.
    private static func installStagedWhisperModel(
        stagingRootURL: URL,
        modelURL: URL,
        coreMLModelDirURL: URL,
        coreMLZipURL: URL,
        fileManager: FileManager
    ) throws {
        try unzipCoreML(
            at: stagingRootURL.appendingPathComponent(coreMLZipURL.lastPathComponent, isDirectory: false),
            using: fileManager
        )

        let stagedURLsByInstallURL = [
            (coreMLModelDirURL, stagingRootURL.appendingPathComponent(coreMLModelDirURL.lastPathComponent, isDirectory: true)),
            (modelURL, stagingRootURL.appendingPathComponent(modelURL.lastPathComponent, isDirectory: false))
        ]
        try? fileManager.removeItem(at: coreMLZipURL)
        for (installURL, stagedURL) in stagedURLsByInstallURL {
            if fileManager.fileExists(atPath: installURL.path) {
                try fileManager.removeItem(at: installURL)
            }
            try fileManager.moveItem(at: stagedURL, to: installURL)
        }
        try? fileManager.removeItem(at: stagingRootURL)
    }

    private static func finalizeStrictManifestModel(
        _ activeDownload: ActiveDownload,
        fileManager: FileManager,
        modelLocator: InstalledDictationModelLocator,
        onInstallPhase: (DictationModelInstallPhase) -> Void
    ) throws {
        var hashes: [String: String] = [:]

        for artifact in activeDownload.descriptor.artifacts {
            let stagedURL = modelLocator.stagedArtifactURL(
                for: activeDownload.modelID,
                relativePath: artifact.relativePath
            )
            guard fileManager.fileExists(atPath: stagedURL.path) else {
                throw NSError(domain: "ModelDownloader", code: 2001)
            }

            hashes[artifact.relativePath] = artifact.expectedSHA256.lowercased()
        }

        guard let manifestFilename = activeDownload.descriptor.manifestFilename else {
            throw NSError(domain: "ModelDownloader", code: 2003)
        }

        let manifest = DictationModelInstallManifest(
            version: DictationModelInstallManifest.currentVersion,
            artifactSHA256ByRelativePath: hashes
        )
        try Self.writeInstallManifest(
            manifest,
            to: modelLocator.stagingRootURL(for: activeDownload.modelID)
                .appendingPathComponent(manifestFilename, isDirectory: false),
            using: fileManager
        )

        onInstallPhase(.installing)
        let installRootURL = modelLocator.installRootURL(for: activeDownload.modelID)
        let previousRootURL = modelLocator.previousInstallRootURL(for: activeDownload.modelID)
        let installSwap = StagedModelInstallSwap(fileManager: fileManager)

        try installSwap.install(
            stagedRootURL: modelLocator.stagingRootURL(for: activeDownload.modelID),
            installRootURL: installRootURL,
            previousRootURL: previousRootURL
        )

        guard modelLocator.strictlyValidatedInstallRootURL(for: activeDownload.modelID) != nil else {
            try? installSwap.restorePrevious(installRootURL: installRootURL, previousRootURL: previousRootURL)
            throw NSError(domain: "ModelDownloader", code: 2004)
        }
    }

    private static func validateWhisperModelFiles(
        fileManager: FileManager,
        modelURL: URL,
        coreMLZipURL: URL,
        minGGMLBytes: Int64
    ) -> Bool {
        guard fileManager.fileExists(atPath: modelURL.path) else { return false }
        if let attributes = try? fileManager.attributesOfItem(atPath: modelURL.path),
           let size = attributes[.size] as? Int64,
           size < minGGMLBytes {
            return false
        }

        return !fileManager.fileExists(atPath: coreMLZipURL.path)
    }

    private static func writeInstallManifest(
        _ manifest: DictationModelInstallManifest,
        to url: URL,
        using fileManager: FileManager
    ) throws {
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: url, options: .atomic)
    }

    func completeSuccessfulDownload(for modelID: DictationModelID) {
        updateInstallPhase(.warmingUp, for: modelID)

        Task { [weak self] in
            guard let self else { return }
            let installSwap = StagedModelInstallSwap(fileManager: self.fileManager)
            let previousRootURL = self.modelLocator.previousInstallRootURL(for: modelID)

            do {
                try await self.postInstallPreparation(modelID)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    guard self.activeDownload?.modelID == modelID else { return }
                    self.debugLog("Download completed successfully for \(modelID.rawValue)")
                    installSwap.discardPrevious(previousRootURL: previousRootURL)
                    var state = self.state(for: modelID)
                    state.isDownloading = false
                    state.progress = 1.0
                    state.errorMessage = nil
                    self.updateDownloadState(state, for: modelID)
                    self.refreshModelStatus()
                    self.finishActiveDownload()
                }
            } catch {
                self.debugLog("Post-install preparation failed for \(modelID.rawValue): \(error)")
                if case .subdirectory = self.modelLocator.descriptor(for: modelID).installLayout {
                    try? installSwap.restorePrevious(
                        installRootURL: self.modelLocator.installRootURL(for: modelID),
                        previousRootURL: previousRootURL
                    )
                }
                self.failActiveDownload(for: modelID, message: Self.userFacingErrorMessage(for: error))
            }
        }
    }

    /// An install swap interrupted before warm-up finished leaves the replaced install
    /// aside. Keep the new install when it is intact, otherwise put the old one back.
    func recoverInterruptedInstallSwaps() {
        let installSwap = StagedModelInstallSwap(fileManager: fileManager)

        for modelID in DictationModelID.allCases {
            guard case .subdirectory = modelLocator.descriptor(for: modelID).installLayout else { continue }
            let previousRootURL = modelLocator.previousInstallRootURL(for: modelID)
            guard fileManager.fileExists(atPath: previousRootURL.path) else { continue }

            if modelLocator.resolvedInstallRootURL(for: modelID) != nil {
                installSwap.discardPrevious(previousRootURL: previousRootURL)
            } else {
                try? installSwap.restorePrevious(
                    installRootURL: modelLocator.installRootURL(for: modelID),
                    previousRootURL: previousRootURL
                )
            }
        }
    }

    func updateInstallPhase(_ phase: DictationModelInstallPhase, for modelID: DictationModelID) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.updateInstallPhase(phase, for: modelID)
            }
            return
        }

        guard activeDownload?.modelID == modelID else { return }
        var state = state(for: modelID)
        state.phase = phase
        updateDownloadState(state, for: modelID)
    }

    private func failActiveDownload(
        for modelID: DictationModelID,
        message: String,
        keepsStagedFiles: Bool = false
    ) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.failActiveDownload(for: modelID, message: message, keepsStagedFiles: keepsStagedFiles)
            }
            return
        }

        debugLog("Download failed for \(modelID.rawValue): \(message)")
        var state = state(for: modelID)
        state.isDownloading = false
        state.progress = 0
        state.errorMessage = message
        updateDownloadState(state, for: modelID)

        if !keepsStagedFiles {
            try? fileManager.removeItem(at: modelLocator.stagingRootURL(for: modelID))
        }

        refreshModelStatus()
        finishActiveDownload()
    }

    func finishActiveDownload() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.finishActiveDownload()
            }
            return
        }

        taskProgress.removeAll()
        artifactsByTaskID.removeAll()
        taskTokensByID.removeAll()
        completedTaskIDs.removeAll()
        activeDownloadSession?.cancel()
        activeDownloadSession = nil
        activeDownload = nil
        syncLegacyWhisperState()
    }

    private static func unzipCoreML(at url: URL, using fileManager: FileManager) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-o", url.path, "-d", url.deletingLastPathComponent().path]

        do {
            try process.run()
            process.waitUntilExit()

            if process.terminationStatus != 0 {
                throw NSError(
                    domain: "ModelDownloader",
                    code: 1002,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to extract model components."]
                )
            }

            // Keep extracted directory authoritative and remove stale zip.
            try fileManager.removeItem(at: url)
        } catch {
            throw error
        }
    }
}
