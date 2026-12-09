import Foundation
import KeyVoxClips
import Testing
@testable import KeyVox_iOS

@MainActor
struct ClipStoreTests {
    private struct StoreFile {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        var url: URL { directory.appendingPathComponent("test.sqlite") }

        init() throws {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        @MainActor
        func openStore() -> ClipStore {
            let url = url
            let store = ClipStore(storeURL: { url })
            store.load()
            return store
        }

        func remove() {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    /// Stores a new clip with `text`, as the clip editor does.
    private func storeClip(_ text: String, in store: ClipStore) throws -> Clip {
        var clip = store.draft()
        clip.text = text
        store.save(clip)
        try #require(store.contains(clip.id))
        return clip
    }

    @Test func blankNewClipIsNotKeptUntilItHasText() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()

        var draft = store.draft()
        store.save(draft)
        #expect(!store.contains(draft.id))
        #expect(store.clips.isEmpty)

        draft.text = "Hello"
        store.save(draft)
        #expect(store.contains(draft.id))
        #expect(file.openStore().clips.map(\.id) == [draft.id])
    }

    @Test func editsToTextShapeAndColorPersist() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        var clip = try storeClip("Before", in: store)
        let otherShape = try #require(ClipShape.allCases.first { $0 != clip.shape })
        let otherColor = try #require(ClipColor.allCases.first { $0 != clip.color })

        clip.text = ""
        clip.shape = otherShape
        clip.color = otherColor
        store.save(clip)

        let stored = try #require(file.openStore().clips.first)
        #expect(stored.id == clip.id)
        #expect(stored.text.isEmpty)
        #expect(stored.shape == otherShape)
        #expect(stored.color == otherColor)
    }

    @Test func starringUnstarringAndReorderingPersistTheStarredOrder() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        let first = try storeClip("First", in: store)
        let second = try storeClip("Second", in: store)
        let third = try storeClip("Third", in: store)

        store.star(first.id)
        store.star(second.id)
        store.star(third.id)
        store.moveStarredClip(third.id, toIndex: 0)
        store.unstar(first.id)

        let expected = StarredClipOrder(clipIDs: [first.id, second.id, third.id])
            .moving(third.id, toIndex: 0)
            .unstarring(first.id)
        #expect(store.starredOrder == expected)
        #expect(store.starredClips.map(\.id) == expected.clipIDs)
        #expect(store.unstarredClips.map(\.id) == [first.id])

        let reopened = file.openStore()
        #expect(reopened.starredOrder == expected)
        #expect(reopened.unstarredClips.map(\.id) == [first.id])
    }

    @Test func deletingAStarredClipRemovesItFromTheStarredOrder() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        let kept = try storeClip("Kept", in: store)
        let deleted = try storeClip("Deleted", in: store)
        store.star(deleted.id)
        store.star(kept.id)

        store.delete(deleted.id)

        let reopened = file.openStore()
        #expect(reopened.clips.map(\.id) == [kept.id])
        #expect(reopened.starredOrder == StarredClipOrder(clipIDs: [kept.id]))
    }

    @Test func orderLeftByTheKeyboardIsSavedWhenTheStoreLoads() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let url = file.url
        var keyboardOrder: [UUID]?
        let store = ClipStore(storeURL: { url }, consumeKeyboardOrder: {
            defer { keyboardOrder = nil }
            return keyboardOrder
        })
        store.load()
        let first = try storeClip("First", in: store)
        let second = try storeClip("Second", in: store)
        let third = try storeClip("Third", in: store)
        store.star(first.id)
        store.star(second.id)
        store.star(third.id)
        let starred = store.starredOrder

        let whileLoaded = [third.id, first.id]
        keyboardOrder = whileLoaded
        store.load()
        #expect(store.starredOrder == starred.arranged(as: whileLoaded))
        #expect(file.openStore().starredOrder == starred.arranged(as: whileLoaded))

        let beforeLoading = [second.id, third.id, first.id]
        let reopened = ClipStore(storeURL: { url }, consumeKeyboardOrder: { beforeLoading })
        reopened.load()
        #expect(reopened.starredOrder == StarredClipOrder(clipIDs: beforeLoading))
        #expect(file.openStore().starredOrder == StarredClipOrder(clipIDs: beforeLoading))
    }

    @Test func newClipsTakeTheirLookFromTheAssigner() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()

        for index in 0..<ClipShape.allCases.count {
            _ = try storeClip("Clip \(index)", in: store)
        }

        #expect(Set(store.clips.map(\.shape)) == Set(ClipShape.allCases))
    }
}
