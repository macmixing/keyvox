import Foundation
import KeyVoxClips

/// The starred clips and Scratch the keyboard's Clips drawer shows, read from the file the
/// containing app hands over (`KeyVoxIPCBridge`); the keyboard never opens the page store. An
/// order the drawer gives the starred clips and Scratch is left for the app to save, and counts here from
/// then on, before the app has saved it.
final class KeyboardStarredClipsStore {
    private let readSnapshot: () -> StarredClipsSnapshot?
    private let pendingOrder: () -> [UUID]?
    private let leaveOrder: ([UUID]) -> Void

    init(
        readSnapshot: @escaping () -> StarredClipsSnapshot? = { KeyVoxIPCBridge.readStarredClipsSnapshot() },
        pendingOrder: @escaping () -> [UUID]? = { KeyVoxIPCBridge.pendingStarredClipOrder() },
        leaveOrder: @escaping ([UUID]) -> Void = { clipIDs in
            KeyVoxIPCBridge.writePendingStarredClipOrder(clipIDs)
            KeyVoxIPCBridge.publishStarredClipOrderChanged()
        }
    ) {
        self.readSnapshot = readSnapshot
        self.pendingOrder = pendingOrder
        self.leaveOrder = leaveOrder
    }

    /// The starred clips and Scratch in the user's order, and Scratch's text, as they stand now, read each time
    /// so the keyboard holds none of it while the drawer is closed. Nothing starred and an empty
    /// Scratch when the app has handed nothing over yet.
    func snapshot() -> StarredClipsSnapshot {
        let snapshot = readSnapshot() ?? StarredClipsSnapshot(clips: [], scratchText: "")
        guard let pendingOrder = pendingOrder() else { return snapshot }
        return snapshot.arranged(as: pendingOrder)
    }

    /// Puts the starred clips and Scratch in the order of `clipIDs` and tells the app to save it.
    func reorder(_ clipIDs: [UUID]) {
        leaveOrder(clipIDs)
    }
}
