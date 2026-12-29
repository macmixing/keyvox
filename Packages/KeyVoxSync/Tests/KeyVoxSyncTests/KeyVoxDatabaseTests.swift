import Combine
import CoreData
import XCTest
@testable import KeyVoxSync

@MainActor
final class KeyVoxDatabaseTests: XCTestCase {
    private var store: TemporaryStore!

    override func setUp() async throws {
        store = try TemporaryStore()
    }

    override func tearDown() async throws {
        store.remove()
    }

    func testStoreTracksHistoryAndPostsRemoteChanges() throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let coordinator = try XCTUnwrap(database.viewContext.persistentStoreCoordinator)
        let options = try XCTUnwrap(coordinator.persistentStores.first?.options)
        XCTAssertEqual(coordinator.persistentStores.first?.url, store.url)
        XCTAssertEqual(options[NSPersistentHistoryTrackingKey] as? NSNumber, true)
        XCTAssertEqual(options[NSPersistentStoreRemoteChangeNotificationPostOptionKey] as? NSNumber, true)
        XCTAssertEqual((database.viewContext.mergePolicy as? NSMergePolicy)?.mergeType, .mergeByPropertyObjectTrumpMergePolicyType)
    }

    func testSavedRecordsPersistAcrossDatabaseInstances() throws {
        do {
            let database = try KeyVoxDatabase(storeURL: store.url)
            let clip = ClipRecord(context: database.viewContext)
            clip.id = UUID()
            clip.text = "Saved"
            try database.save()
        }

        let reopened = try KeyVoxDatabase(storeURL: store.url)
        let clips = try reopened.viewContext.fetch(ClipRecord.fetchRequest())
        XCTAssertEqual(clips.map(\.text), ["Saved"])
    }

    /// Another writer's change is in the view context as soon as the merge returns, so the history
    /// token is saved right after it with no delay.
    func testAnotherWritersChangeIsMergedAndItsTokenSaved() async throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let scratch = ScratchRecord(context: database.viewContext)
        scratch.text = "Before"
        try database.save()
        try await waitForMerge(in: database)

        let writer = try KeyVoxDatabase(storeURL: store.url)
        let writersScratch = try XCTUnwrap(try writer.viewContext.fetch(ScratchRecord.fetchRequest()).first)
        writersScratch.text = "After"
        try writer.save()

        try await waitForMerge(in: database)
        XCTAssertEqual(scratch.text, "After")
        let coordinator = try XCTUnwrap(database.viewContext.persistentStoreCoordinator)
        XCTAssertEqual(HistoryTokenFile(storeURL: store.url).read(), coordinator.currentPersistentHistoryToken(fromStores: nil))
    }

    /// Another writer's delete needs no save of its own, so changes after it keep arriving and
    /// nothing is written back.
    func testAnotherWritersDeletesLeaveNothingUnsavedAndLaterChangesArrive() async throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let kept = makeClip("Kept", in: database)
        let deleted = [makeClip("First", in: database), makeClip("Second", in: database)]
        let scratch = ScratchRecord(context: database.viewContext)
        scratch.text = "Scratch"
        try database.save()
        try await waitForMerge(in: database)

        let writer = try KeyVoxDatabase(storeURL: store.url)
        for clip in deleted {
            writer.viewContext.delete(try writersClip(clip.id, in: writer))
            try writer.save()
            try await waitForMerge(in: database)
            XCTAssertFalse(database.viewContext.hasChanges)
        }
        writer.viewContext.delete(try XCTUnwrap(try writer.viewContext.fetch(ScratchRecord.fetchRequest()).first))
        try writer.save()
        try await waitForMerge(in: database)
        XCTAssertFalse(database.viewContext.hasChanges)

        let history = try historyCount(in: writer)
        try database.save()
        XCTAssertEqual(try historyCount(in: writer), history)

        try writersClip(kept.id, in: writer).text = "Theirs"
        try writer.save()
        try await waitForMerge(in: database)
        XCTAssertEqual(kept.text, "Theirs")
        XCTAssertEqual(try database.viewContext.fetch(ClipRecord.fetchRequest()), [kept])
        XCTAssertEqual(try database.viewContext.count(for: ScratchRecord.fetchRequest()), 0)
    }

    /// A delete arriving during an unsaved edit neither drops the edit nor saves it early.
    func testAnotherWritersDeleteWaitsForAnUnsavedEditAndKeepsIt() async throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let edited = makeClip("Before", in: database)
        let deleted = makeClip("Deleted", in: database)
        try database.save()
        try await waitForMerge(in: database)

        edited.text = "Unsaved edit"
        let writer = try KeyVoxDatabase(storeURL: store.url)
        writer.viewContext.delete(try writersClip(deleted.id, in: writer))
        try writer.save()
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(edited.text, "Unsaved edit")
        XCTAssertTrue(database.viewContext.hasChanges)
        XCTAssertEqual(try writersClip(edited.id, in: KeyVoxDatabase(storeURL: store.url)).text, "Before")

        try database.save()
        XCTAssertFalse(database.viewContext.hasChanges)
        XCTAssertEqual(try database.viewContext.fetch(ClipRecord.fetchRequest()).map(\.text), ["Unsaved edit"])
        let reopened = try KeyVoxDatabase(storeURL: store.url)
        XCTAssertEqual(try reopened.viewContext.fetch(ClipRecord.fetchRequest()).map(\.text), ["Unsaved edit"])
    }

    func testChangesWaitForUnsavedEditsAndMergeOnTheNextSave() async throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let clip = ClipRecord(context: database.viewContext)
        clip.id = UUID()
        clip.text = "Clip"
        let scratch = ScratchRecord(context: database.viewContext)
        scratch.text = "Scratch"
        try database.save()
        try await waitForMerge(in: database)

        let writer = try KeyVoxDatabase(storeURL: store.url)
        let writersScratch = try XCTUnwrap(try writer.viewContext.fetch(ScratchRecord.fetchRequest()).first)
        writersScratch.text = "Theirs"

        clip.text = "Unsaved edit"
        var merges = 0
        let watch = database.changesMerged.sink { merges += 1 }
        try writer.save()
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(merges, 0)
        XCTAssertEqual(clip.text, "Unsaved edit")
        XCTAssertEqual(scratch.text, "Scratch")

        try database.save()
        XCTAssertGreaterThan(merges, 0)
        XCTAssertEqual(clip.text, "Unsaved edit")
        XCTAssertEqual(scratch.text, "Theirs")
        watch.cancel()
    }

    func testOwnSavesMoveTheTokenOnWithoutAnotherWritersChange() async throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        var otherWritersMerges = 0
        let watch = database.otherWritersChangesMerged.sink { otherWritersMerges += 1 }

        let scratch = ScratchRecord(context: database.viewContext)
        scratch.text = "Own"
        try database.save()
        try await waitForMerge(in: database)

        XCTAssertEqual(otherWritersMerges, 0)
        let coordinator = try XCTUnwrap(database.viewContext.persistentStoreCoordinator)
        XCTAssertEqual(HistoryTokenFile(storeURL: store.url).read(), coordinator.currentPersistentHistoryToken(fromStores: nil))
        watch.cancel()
    }

    /// A save that does not say who made it, as one from another context or an earlier version of
    /// the app, is another writer's, also when it arrives between the database's own saves.
    func testUnsignedChangeBetweenOwnSavesIsMergedAsAnotherWriters() async throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let clip = ClipRecord(context: database.viewContext)
        clip.id = UUID()
        clip.text = "Clip"
        let scratch = ScratchRecord(context: database.viewContext)
        scratch.text = "Scratch"
        try database.save()
        try await waitForMerge(in: database)

        let writer = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        writer.persistentStoreCoordinator = database.viewContext.persistentStoreCoordinator
        let writersScratch = try XCTUnwrap(try writer.fetch(ScratchRecord.fetchRequest()).first)
        writersScratch.text = "Theirs"

        var otherWritersMerges = 0
        let watch = database.otherWritersChangesMerged.sink { otherWritersMerges += 1 }
        clip.text = "Own before"
        try database.save()
        try writer.save()
        clip.text = "Own after"
        try database.save()
        try await waitForMerge(in: database)

        XCTAssertGreaterThan(otherWritersMerges, 0)
        XCTAssertEqual(clip.text, "Own after")
        XCTAssertEqual(scratch.text, "Theirs")
        XCTAssertFalse(database.viewContext.hasChanges)
        watch.cancel()
    }

    /// The app can stop after a save and before that save is merged, and the next run treats it as
    /// another writer's.
    func testSaveFromAnEarlierRunIsMergedAsAnotherWriters() async throws {
        do {
            let database = try KeyVoxDatabase(storeURL: store.url)
            let clip = ClipRecord(context: database.viewContext)
            clip.id = UUID()
            clip.text = "First"
            try database.save()
            try await waitForMerge(in: database)
            clip.text = "Not merged"
            try database.save()
        }

        let reopened = try KeyVoxDatabase(storeURL: store.url)
        var otherWritersMerges = 0
        let watch = reopened.otherWritersChangesMerged.sink { otherWritersMerges += 1 }
        let clip = try XCTUnwrap(try reopened.viewContext.fetch(ClipRecord.fetchRequest()).first)
        clip.shape = "circle"
        try reopened.save()
        try await waitForMerge(in: reopened)

        XCTAssertEqual(otherWritersMerges, 1)
        XCTAssertEqual(clip.text, "Not merged")
        watch.cancel()
    }

    /// When history was purged before it was merged, listeners are told to read the store again.
    func testPurgedHistoryIsReloadedAsAnotherWritersChange() async throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let clip = ClipRecord(context: database.viewContext)
        clip.id = UUID()
        clip.text = "Clip"
        let scratch = ScratchRecord(context: database.viewContext)
        scratch.text = "Before"
        try database.save()
        try await waitForMerge(in: database)

        var otherWritersMerges = 0
        let watch = database.otherWritersChangesMerged.sink { otherWritersMerges += 1 }
        clip.text = "Unsaved edit"
        let writer = try KeyVoxDatabase(storeURL: store.url)
        let writersScratch = try XCTUnwrap(try writer.viewContext.fetch(ScratchRecord.fetchRequest()).first)
        writersScratch.text = "After"
        try writer.save()
        try writer.viewContext.execute(NSPersistentHistoryChangeRequest.deleteHistory(before: Date.distantFuture))
        try await Task.sleep(for: .milliseconds(500))

        try database.save()
        XCTAssertEqual(otherWritersMerges, 1)
        XCTAssertEqual(clip.text, "Unsaved edit")
        let request = ScratchRecord.fetchRequest()
        request.shouldRefreshRefetchedObjects = true
        XCTAssertEqual(try database.viewContext.fetch(request).map(\.text), ["After"])
        watch.cancel()
    }

    private func waitForMerge(in database: KeyVoxDatabase) async throws {
        let merged = expectation(description: "merged")
        let watch = database.changesMerged.first().sink { merged.fulfill() }
        await fulfillment(of: [merged], timeout: 5)
        watch.cancel()
    }

    private func makeClip(_ text: String, in database: KeyVoxDatabase) -> ClipRecord {
        let clip = ClipRecord(context: database.viewContext)
        clip.id = UUID()
        clip.text = text
        return clip
    }

    private func writersClip(_ id: UUID?, in database: KeyVoxDatabase) throws -> ClipRecord {
        try XCTUnwrap(try database.viewContext.fetch(ClipRecord.fetchRequest()).first { $0.id == id })
    }

    /// How many saves the store's history holds.
    private func historyCount(in database: KeyVoxDatabase) throws -> Int {
        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: nil as NSPersistentHistoryToken?)
        let result = try database.viewContext.execute(request) as? NSPersistentHistoryResult
        return try XCTUnwrap(result?.result as? [NSPersistentHistoryTransaction]).count
    }
}
