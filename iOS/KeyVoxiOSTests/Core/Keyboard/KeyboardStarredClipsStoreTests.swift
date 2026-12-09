import Foundation
import KeyVoxClips
import Testing
@testable import KeyVox_iOS

/// The keyboard shows the starred clips the app handed over, in an order the drawer left for the
/// app as soon as it is left, and shows nothing starred before the app has handed anything over.
struct KeyboardStarredClipsStoreTests {
    private let first = StarredClipSnapshotItem(id: UUID(), text: "first", shape: ClipShape.allCases[0], color: ClipColor.allCases[0])
    private let second = StarredClipSnapshotItem(id: UUID(), text: "second", shape: ClipShape.allCases[1], color: ClipColor.allCases[1])

    @Test func showsWhatTheAppHandedOver() {
        let handedOver = StarredClipsSnapshot(clips: [first, second], scratchText: "scratch")
        let store = KeyboardStarredClipsStore(readSnapshot: { handedOver }, pendingOrder: { nil }, leaveOrder: { _ in })

        #expect(store.snapshot() == handedOver)
    }

    @Test func showsNothingStarredBeforeTheAppHandsAnythingOver() {
        let store = KeyboardStarredClipsStore(readSnapshot: { nil }, pendingOrder: { nil }, leaveOrder: { _ in })

        #expect(store.snapshot().clips.isEmpty)
        #expect(store.snapshot().scratchText.isEmpty)
    }

    @Test func anOrderLeftForTheAppCountsBeforeTheAppSavesIt() {
        let handedOver = StarredClipsSnapshot(clips: [first, second], scratchText: "scratch")
        var left: [UUID]?
        let store = KeyboardStarredClipsStore(
            readSnapshot: { handedOver },
            pendingOrder: { left },
            leaveOrder: { left = $0 }
        )

        store.reorder([second.id, first.id])

        #expect(left == [second.id, first.id])
        #expect(store.snapshot().clips == [second, first])
        #expect(store.snapshot().scratchText == handedOver.scratchText)
    }
}
