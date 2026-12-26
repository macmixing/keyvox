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
