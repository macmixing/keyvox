import Foundation
import KeyVoxClips

/// The KeyVox Clips handoff between the containing app and the keyboard. The app writes the
/// starred clips and Scratch to one file in the App Group, which is all the keyboard reads of
/// them. The keyboard leaves the order its drawer put the starred clips and Scratch in for the app
/// to save.
extension KeyVoxIPCBridge {
    private enum StarredClipsFile {
        static let directoryName = "Clips"
        static let fileName = "starred-clips.json"
    }

    // MARK: - Write (Main App)

    static func writeStarredClipsSnapshot(_ snapshot: StarredClipsSnapshot, fileManager: FileManager = .default) {
        guard let url = starredClipsSnapshotURL(fileManager: fileManager),
              let data = try? JSONEncoder().encode(snapshot) else { return }
        try? fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: nil
        )
        try? data.write(to: url, options: .atomic)
    }

    /// The order the keyboard left, taken so it is saved once.
    static func consumePendingStarredClipOrder() -> [UUID]? {
        guard let clipIDs = pendingStarredClipOrder() else { return nil }
        defaults?.removeObject(forKey: Key.pendingStarredClipOrder)
        return clipIDs
    }

    // MARK: - Write (Keyboard)

    static func writePendingStarredClipOrder(_ clipIDs: [UUID]) {
        defaults?.set(clipIDs.map(\.uuidString), forKey: Key.pendingStarredClipOrder)
    }

    static func publishStarredClipOrderChanged() {
        postDarwinNotification(named: Notification.starredClipOrderChanged)
    }

    // MARK: - Read (Keyboard)

    /// The snapshot the app last wrote, or nil when there is none or it is in a format this
    /// version does not know.
    static func readStarredClipsSnapshot(fileManager: FileManager = .default) -> StarredClipsSnapshot? {
        guard let url = starredClipsSnapshotURL(fileManager: fileManager),
              let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(StarredClipsSnapshot.self, from: data),
              snapshot.formatVersion == StarredClipsSnapshot.currentFormatVersion else {
            return nil
        }
        return snapshot
    }

    /// The order the keyboard left that the app has not saved yet.
    static func pendingStarredClipOrder() -> [UUID]? {
        defaults?.stringArray(forKey: Key.pendingStarredClipOrder)?.compactMap(UUID.init(uuidString:))
    }

    private static func starredClipsSnapshotURL(fileManager: FileManager) -> URL? {
        fileManager
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(StarredClipsFile.directoryName, isDirectory: true)
            .appendingPathComponent(StarredClipsFile.fileName, isDirectory: false)
    }
}
