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
}
