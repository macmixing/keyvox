import Foundation

extension PocketTTSModelManager {
    func installVoiceEnsuringSharedModel(_ voice: AppSettingsStore.TTSVoice) {
        pendingVoiceInstallAfterSharedModel = voice

        if assetLocator.isSharedModelInstalled() {
            pendingVoiceInstallAfterSharedModel = nil
            if assetLocator.isVoiceInstalled(voice) == false {
                downloadVoice(voice)
            }
            return
        }

        downloadSharedModel()
    }

    func repairVoiceEnsuringSharedModel(_ voice: AppSettingsStore.TTSVoice) {
        if assetLocator.isSharedModelInstalled() {
            repairVoiceIfNeeded(voice)
            return
        }

        repairSharedModel(queuedVoiceAfterSharedModel: voice)
    }

    func downloadSharedModel() {
        guard installTask == nil else { return }
        if let existingJob = backgroundDownloadCoordinator.loadJob(), existingJob.target != .sharedModel {
            return
        }
        activeInstallTarget = .sharedModel

        installTask = Task {
            var installError: Error?
            defer {
                installTask = nil
                if let installError {
                    sharedModelInstallState = .failed(installError.localizedDescription)
                } else {
                    refreshStatus()
                }
            }

            do {
                Self.log("Shared model install requested.")
                sharedModelInstallState = .downloading(progress: 0)

                if let existingJob = backgroundDownloadCoordinator.loadJob() {
                    try await backgroundDownloadCoordinator.startOrResumeJob(existingJob)
                    return
                }

                try await startBackgroundInstall(
                    descriptor: PocketTTSModelCatalog.sharedModelDescriptor,
                    target: .sharedModel,
                    queuedVoiceAfterSharedModel: pendingVoiceInstallAfterSharedModel
                )
                pendingVoiceInstallAfterSharedModel = nil
            } catch {
                Self.log("Shared model install failed with error: \(error.localizedDescription)")
                installError = error
                pendingVoiceInstallAfterSharedModel = nil
            }
        }
    }

    func deleteModel() {
        deleteSharedModel()
    }

    func deleteSharedModel() {
        Self.log("Deleting installed PocketTTS shared model assets.")
        onDidInvalidateInstalledAssets?()
        installTask?.cancel()
        installTask = nil
        backgroundDownloadCoordinator.cancelAndClearJob()
        activeInstallTarget = nil
        pendingVoiceInstallAfterSharedModel = nil

        if let rootURL = SharedPaths.pocketTTSRootDirectoryURL(fileManager: fileManager) {
            try? fileManager.removeItem(at: rootURL)
        }
        refreshStatus()
    }

    func repairModelIfNeeded() {
        repairSharedModelIfNeeded()
    }

    func repairSharedModelIfNeeded() {
        repairSharedModel(queuedVoiceAfterSharedModel: nil)
    }

    /// Continues an unfinished download of the shared model, or downloads it again from scratch. Only the shared
    /// model's own files are cleared first, so installed voices stay in place.
    private func repairSharedModel(queuedVoiceAfterSharedModel queuedVoice: AppSettingsStore.TTSVoice?) {
        guard !continueStoredDownload(of: .sharedModel, queuedVoiceAfterSharedModel: queuedVoice) else { return }

        Self.log("Clearing PocketTTS shared model assets for repair.")
        onDidInvalidateInstalledAssets?()
        installTask?.cancel()
        installTask = nil
        backgroundDownloadCoordinator.cancelAndClearJob()
        activeInstallTarget = nil
        pendingVoiceInstallAfterSharedModel = queuedVoice

        if let modelURL = SharedPaths.pocketTTSModelDirectoryURL(fileManager: fileManager) {
            try? fileManager.removeItem(at: modelURL)
        }
        if let manifestURL = assetLocator.sharedModelManifestURL() {
            try? fileManager.removeItem(at: manifestURL)
        }
        refreshStatus()
        downloadSharedModel()
    }

    func downloadVoice(_ voice: AppSettingsStore.TTSVoice) {
        guard installTask == nil else { return }
        if let existingJob = backgroundDownloadCoordinator.loadJob(), existingJob.target != .voice(voice) {
            return
        }
        activeInstallTarget = .voice(voice)

        installTask = Task {
            var installError: Error?
            defer {
                installTask = nil
                if let installError {
                    voiceInstallStates[voice] = .failed(installError.localizedDescription)
                } else {
                    refreshStatus()
                }
            }

            do {
                voiceInstallStates[voice] = .downloading(progress: 0)
                if let existingJob = backgroundDownloadCoordinator.loadJob() {
                    try await backgroundDownloadCoordinator.startOrResumeJob(existingJob)
                    return
                }

                try await startBackgroundInstall(
                    descriptor: PocketTTSModelCatalog.voiceDescriptor(for: voice),
                    target: .voice(voice)
                )
            } catch {
                Self.log("Voice install failed for \(voice.rawValue) with error: \(error.localizedDescription)")
                installError = error
            }
        }
    }

    func deleteVoice(_ voice: AppSettingsStore.TTSVoice) {
        onDidInvalidateInstalledAssets?()
        if backgroundDownloadCoordinator.loadJob()?.target == .voice(voice) {
            backgroundDownloadCoordinator.cancelAndClearJob()
        }
        if let voiceRootURL = SharedPaths.pocketTTSVoiceDirectoryURL(fileManager: fileManager)?
            .appendingPathComponent(voice.rawValue, isDirectory: true) {
            try? fileManager.removeItem(at: voiceRootURL)
        }
        voiceInstallStates[voice] = .notInstalled
        refreshStatus()
    }

    /// Continues an unfinished download of the voice, or downloads it again from scratch.
    func repairVoiceIfNeeded(_ voice: AppSettingsStore.TTSVoice) {
        guard !continueStoredDownload(of: .voice(voice)) else { return }

        deleteVoice(voice)
        downloadVoice(voice)
    }

    func replaceDamagedDownload(_ damagedJob: PocketTTSBackgroundDownloadJob) {
        let job = PocketTTSBackgroundDownloadJob(
            target: damagedJob.target,
            descriptor: PocketTTSModelCatalog.descriptor(for: damagedJob.target),
            queuedVoiceAfterSharedModel: damagedJob.queuedVoiceAfterSharedModel,
            redownloadsWhenDamaged: false
        )
        backgroundDownloadCoordinator.updateLoadedJob { $0 = job }
        download(job.target)
    }

    private func continueStoredDownload(
        of target: PocketTTSInstallTarget,
        queuedVoiceAfterSharedModel queuedVoice: AppSettingsStore.TTSVoice? = nil
    ) -> Bool {
        guard let job = backgroundDownloadCoordinator.loadJob(), job.target == target,
              job.canContinue(for: PocketTTSModelCatalog.descriptor(for: target)) else {
            return false
        }
        backgroundDownloadCoordinator.updateLoadedJob { $0.queuedVoiceAfterSharedModel = queuedVoice }
        download(target)
        return true
    }

    private func download(_ target: PocketTTSInstallTarget) {
        switch target {
        case .sharedModel:
            downloadSharedModel()
        case .voice(let voice):
            downloadVoice(voice)
        }
    }
}
