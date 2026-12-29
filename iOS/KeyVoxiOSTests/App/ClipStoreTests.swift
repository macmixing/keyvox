import CoreData
import Foundation
import KeyVoxClips
import KeyVoxSync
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
        func database() -> AppDatabase {
            let url = url
            return AppDatabase(storeURL: { url }, syncsWithICloud: false)
        }

        @MainActor
        func clipStore(
            consumeKeyboardOrder: @escaping () -> [UUID]? = { KeyVoxIPCBridge.consumePendingStarredClipOrder() }
        ) -> ClipStore {
            let database = database()
            return ClipStore(
                database: database,
                scratchStore: ScratchStore(database: database),
                consumeKeyboardOrder: consumeKeyboardOrder
            )
        }

        @MainActor
        func openStore() -> ClipStore {
            let store = clipStore()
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

    @Test func everyKindOfChangeIsPublishedAsItIsSaved() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        var clip = try storeClip("First", in: store)
        let second = try storeClip("Second", in: store)
        let third = try storeClip("Third", in: store)
        let otherShape = try #require(ClipShape.allCases.first { $0 != clip.shape })
        let otherColor = try #require(ClipColor.allCases.first { $0 != clip.color })

        let changes: [() -> Void] = [
            { clip.text += "Edited"; store.save(clip) },
            { clip.text += "Typed"; store.edit(clip); store.load() },
            { clip.shape = otherShape; store.save(clip) },
            { clip.color = otherColor; store.save(clip) },
            { store.moveStarredClip(third.id, toIndex: 0) },
            { store.unstar(clip.id) },
            { store.unstar(second.id) },
            { store.star(clip.id) },
            { store.delete(second.id) },
            { store.delete(third.id) },
        ]
        for change in changes {
            // Coming back to the app with nothing left unsaved, so only the change itself can publish.
            store.load()
            let before = (store.clips, store.starredOrder, store.unstarredClips)
            change()
            let reopened = file.openStore()
            #expect(before != (store.clips, store.starredOrder, store.unstarredClips))
            #expect(store.clips == reopened.clips)
            #expect(store.starredOrder == reopened.starredOrder)
            #expect(store.unstarredClips == reopened.unstarredClips)
        }
    }

    @Test func orderLeftByTheKeyboardIsSavedWhenTheStoreLoads() throws {
        let file = try StoreFile()
        defer { file.remove() }
        var keyboardOrder: [UUID]?
        let store = file.clipStore(consumeKeyboardOrder: {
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
        let reopened = file.clipStore(consumeKeyboardOrder: { beforeLoading })
        reopened.load()
        #expect(reopened.starredOrder == StarredClipOrder(clipIDs: beforeLoading))
        #expect(file.openStore().starredOrder == StarredClipOrder(clipIDs: beforeLoading))
    }

    @Test func starredClipsSharingAPositionAreOrderedByIdentifier() async throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        let clipIDs = [try storeClip("First", in: store).id, try storeClip("Second", in: store).id]
        let expected = clipIDs.sorted { $0.uuidString < $1.uuidString }
        store.moveStarredClip(expected[0], toIndex: expected.count - 1)
        #expect(store.starredOrder.clipIDs == expected.reversed())

        // Another writer's reorder gives both clips the same position, as two devices reordering
        // offline can.
        let other = try file.database().open().viewContext
        for clip in try other.fetch(NSFetchRequest<NSManagedObject>(entityName: "Clip")) {
            clip.setValue(0, forKey: "starredPosition")
        }
        try other.save()

        try await waitUntil { store.starredOrder.clipIDs == expected }
        #expect(file.openStore().starredOrder.clipIDs == expected)
    }

    @Test(arguments: [UUID().uuidString, nil] as [String?])
    func unavailableShapeKeepsClipEditableAndStarred(storedShape: String?) throws {
        let file = try StoreFile()
        defer { file.remove() }
        let id = UUID()
        let context = try file.database().open().viewContext
        let record = ClipRecord(context: context)
        record.id = id
        record.text = id.uuidString
        record.shape = storedShape
        record.color = ClipColor.red.rawValue
        record.starredPosition = 0
        try context.save()

        let store = file.openStore()
        var clip = try #require(store.starredClips.first)
        #expect(clip.id == id)
        #expect(clip.text == id.uuidString)
        #expect(clip.shape == .circle)
        #expect(clip.color == .red)
        #expect(!store.save(clip))

        clip.text = UUID().uuidString
        clip.color = .mint
        #expect(store.save(clip))
        let saved = try #require(try file.database().open().viewContext.fetch(ClipRecord.fetchRequest()).first)
        #expect(saved.shape == storedShape)
        #expect(saved.text == clip.text)
        #expect(saved.color == clip.color.rawValue)

        clip.shape = .moon
        #expect(store.save(clip))
        #expect(file.openStore().starredClips.first?.shape == .moon)
    }

    @Test func starredPositionOfAClipWithAnUnknownColorIsKept() async throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        let first = try storeClip("First", in: store)
        let second = try storeClip("Second", in: store)

        // A newer version can store a clip in a color this build does not know.
        let unknownID = UUID()
        let other = try file.database().open().viewContext
        let unknown = NSEntityDescription.insertNewObject(forEntityName: "Clip", into: other)
        unknown.setValue(unknownID, forKey: "id")
        unknown.setValue("Newer", forKey: "text")
        unknown.setValue(first.shape.rawValue, forKey: "shape")
        unknown.setValue(UUID().uuidString, forKey: "color")
        unknown.setValue(5, forKey: "starredPosition")
        try other.save()
        try await waitUntil { store.contains(unknownID) }
        #expect(!store.clips.map(\.id).contains(unknownID))

        store.moveStarredClip(second.id, toIndex: 0)
        store.unstar(first.id)
        store.star(first.id)
        store.delete(second.id)

        let request = NSFetchRequest<NSManagedObject>(entityName: "Clip")
        request.predicate = NSPredicate(format: "id == %@", unknownID as CVarArg)
        let stored = try #require(try file.database().open().viewContext.fetch(request).first)
        #expect((stored.value(forKey: "starredPosition") as? NSNumber)?.intValue == 5)
    }

    @Test func changesAfterAnotherWritersDeletesArriveWithoutASaveHere() async throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        let kept = try storeClip("Kept", in: store)
        let deletedIDs = [try storeClip("First", in: store).id, try storeClip("Second", in: store).id]

        let other = try file.database().open().viewContext
        for id in deletedIDs {
            other.delete(try record(id, in: other))
            try other.save()
            try await waitUntil { !store.contains(id) }
        }
        let edited = UUID().uuidString
        try record(kept.id, in: other).text = edited
        try other.save()

        try await waitUntil { store.clips.map(\.text) == [edited] }
        #expect(store.starredClips.map(\.id) == [kept.id])
    }

    @Test func typingOnInAClipAnotherWriterDeletedKeepsTheClip() async throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        var clip = try storeClip("Clip", in: store)

        let other = try file.database().open().viewContext
        other.delete(try record(clip.id, in: other))
        try other.save()
        try await waitUntil { !store.contains(clip.id) }

        clip.text = UUID().uuidString
        store.edit(clip)
        store.savePendingEdits()
        #expect(store.hasSaved(clip.id))
        #expect(file.openStore().clips.map(\.text) == [clip.text])
    }

    @Test func newClipsAreStarredAtTheEndOfTheStarredOrder() throws {
        let file = try StoreFile()
        defer { file.remove() }
        let store = file.openStore()
        let first = try storeClip("First", in: store)
        let second = try storeClip("Second", in: store)
        store.moveStarredClip(second.id, toIndex: 0)

        let third = try storeClip("Third", in: store)

        let expected = StarredClipOrder(clipIDs: [second.id, first.id, third.id])
        #expect(store.starredOrder == expected)
        #expect(store.unstarredClips.isEmpty)
        #expect(file.openStore().starredOrder == expected)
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

    private func record(_ id: UUID, in context: NSManagedObjectContext) throws -> ClipRecord {
        try #require(try context.fetch(ClipRecord.fetchRequest()).first { $0.id == id })
    }
}
