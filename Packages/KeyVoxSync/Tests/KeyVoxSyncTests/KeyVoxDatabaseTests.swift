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

    private func waitForMerge(in database: KeyVoxDatabase) async throws {
        let merged = expectation(description: "merged")
        let watch = database.changesMerged.first().sink { merged.fulfill() }
        await fulfillment(of: [merged], timeout: 5)
        watch.cancel()
    }
}
