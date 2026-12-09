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

    @Test func addedClipKeepsItsTextExactlyAndPersists() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let text = "  Line one\n\nLine two  "

        let added = try #require(file.openStore().addClip(text: text))

        let reopened = file.openStore()
        #expect(reopened.clips == [added])
        #expect(reopened.clips.first?.text == text)
        #expect(reopened.starredOrder.isEmpty)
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
        var clip = try #require(store.addClip(text: "Before"))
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
        let first = try #require(store.addClip(text: "First"))
        let second = try #require(store.addClip(text: "Second"))
        let third = try #require(store.addClip(text: "Third"))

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
        let kept = try #require(store.addClip(text: "Kept"))
        let deleted = try #require(store.addClip(text: "Deleted"))
        store.star(deleted.id)
        store.star(kept.id)

        store.delete(deleted.id)

        let reopened = file.openStore()
        #expect(reopened.clips.map(\.id) == [kept.id])
        #expect(reopened.starredOrder == StarredClipOrder(clipIDs: [kept.id]))
    }

    @Test func newClipsTakeTheirLookFromTheAssigner() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()

        for index in 0..<ClipShape.allCases.count {
            _ = try #require(store.addClip(text: "Clip \(index)"))
        }

        #expect(Set(store.clips.map(\.shape)) == Set(ClipShape.allCases))
    }
}
