import Foundation

/// Keeps one recovery as a small record and a separate audio file that the record names.
/// The audio is always written first and the record swapped in after it, so at every moment the record
/// on disk is either the previous recovery with its own audio or the new one with its own.
struct InterruptedCaptureRecoveryStore {
    let fileManager: FileManager
    let recoveryURLProvider: () -> URL?

    /// The waiting recovery, if its audio is complete. Does not read the audio.
    func recovery() -> InterruptedCaptureRecovery? {
        guard let recoveryURL = recoveryURLProvider(),
              fileManager.fileExists(atPath: recoveryURL.path) else {
            return nil
        }
        guard let record = record(at: recoveryURL) else {
            return convertLegacyFile(at: recoveryURL)?.recovery
        }

        let isComplete = audioFiles(for: recoveryURL).isComplete(
            id: record.audioID,
            frameCount: record.recovery.audioFrameCount
        )
        return isComplete ? record.recovery : nil
    }

    func load() -> InterruptedCaptureRecoveryPayload? {
        guard let recoveryURL = recoveryURLProvider(),
              fileManager.fileExists(atPath: recoveryURL.path) else {
            return nil
        }
        guard let record = record(at: recoveryURL) else {
            return convertLegacyFile(at: recoveryURL)
        }

        return audioFiles(for: recoveryURL)
            .read(id: record.audioID, frameCount: record.recovery.audioFrameCount)
            .map { InterruptedCaptureRecoveryPayload(recovery: record.recovery, audioFrames: $0) }
    }

    func save(_ payload: InterruptedCaptureRecoveryPayload) throws {
        guard let recoveryURL = recoveryURLProvider() else {
            throw CocoaError(.fileNoSuchFile)
        }
        // A record that disagrees with its audio could never be loaded, and would replace one that can.
        guard payload.recovery.audioFrameCount == payload.audioFrames.count else {
            throw CocoaError(.coderInvalidValue)
        }

        let audioFiles = audioFiles(for: recoveryURL)
        let record = InterruptedCaptureRecoveryRecord(recovery: payload.recovery, audioID: UUID())
        do {
            try audioFiles.write(payload.audioFrames, id: record.audioID)
            try write(record, to: recoveryURL)
        } catch {
            // A write can report an error after the new record is already in place.
            if self.record(at: recoveryURL) != record {
                audioFiles.remove(id: record.audioID)
            }
            throw error
        }
        audioFiles.removeAll(except: record.audioID)
    }

    /// Changes the status of the stored recovery and leaves its audio alone.
    func updateStatus(_ status: InterruptedCaptureRecovery.Status, failureReason: String? = nil) throws {
        guard let recoveryURL = recoveryURLProvider() else {
            throw CocoaError(.fileNoSuchFile)
        }

        if var record = record(at: recoveryURL) {
            record.recovery.status = status
            record.recovery.failureReason = failureReason
            try write(record, to: recoveryURL)
        } else if var payload = InterruptedCaptureLegacyFile.read(from: recoveryURL) {
            payload.recovery.status = status
            payload.recovery.failureReason = failureReason
            try save(payload)
        } else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    func clear() throws {
        guard let recoveryURL = recoveryURLProvider() else { return }

        // The record goes first: audio without a record is a leftover, a record without audio is not allowed.
        if fileManager.fileExists(atPath: recoveryURL.path) {
            try fileManager.removeItem(at: recoveryURL)
        }
        audioFiles(for: recoveryURL).removeAll()
    }

    /// Removes audio that no record names, left when the app was stopped partway through a save or clear.
    /// A record that is there but cannot be read, as before the first unlock, keeps all audio.
    func removeLeftoverAudio() {
        guard let recoveryURL = recoveryURLProvider() else { return }

        if !fileManager.fileExists(atPath: recoveryURL.path) {
            audioFiles(for: recoveryURL).removeAll()
        } else if let record = record(at: recoveryURL) {
            audioFiles(for: recoveryURL).removeAll(except: record.audioID)
        }
    }

    /// Stores a legacy file in the current format, so its audio is decoded once instead of on every check.
    /// If that fails the legacy file is untouched and its contents are still returned.
    private func convertLegacyFile(at recoveryURL: URL) -> InterruptedCaptureRecoveryPayload? {
        guard let payload = InterruptedCaptureLegacyFile.read(from: recoveryURL) else { return nil }
        try? save(payload)
        return payload
    }

    private func record(at recoveryURL: URL) -> InterruptedCaptureRecoveryRecord? {
        guard let data = try? Data(contentsOf: recoveryURL) else { return nil }
        return try? PropertyListDecoder().decode(InterruptedCaptureRecoveryRecord.self, from: data)
    }

    private func write(_ record: InterruptedCaptureRecoveryRecord, to recoveryURL: URL) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(record).write(to: recoveryURL, options: .atomic)
    }

    private func audioFiles(for recoveryURL: URL) -> InterruptedCaptureAudioFiles {
        InterruptedCaptureAudioFiles(
            fileManager: fileManager,
            directoryURL: recoveryURL.deletingPathExtension().appendingPathExtension("audio")
        )
    }
}
