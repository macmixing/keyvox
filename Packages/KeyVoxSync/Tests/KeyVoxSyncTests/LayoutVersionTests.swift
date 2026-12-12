import CoreData
import XCTest
@testable import KeyVoxSync

@MainActor
final class LayoutVersionTests: XCTestCase {
    private var store: TemporaryStore!

    override func setUp() async throws {
        store = try TemporaryStore()
    }

    override func tearDown() async throws {
        store.remove()
    }

    func testSavedRecordsStoreThisBuildsLayoutVersion() throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let clip = ClipRecord(context: database.viewContext)
        let scratch = ScratchRecord(context: database.viewContext)
        try database.save()
        XCTAssertEqual(clip.layoutVersion, KeyVoxDataLayout.version)
        XCTAssertEqual(scratch.layoutVersion, KeyVoxDataLayout.version)
    }

    func testRecordsFromANewerLayoutStayHidden() throws {
        let database = try KeyVoxDatabase(storeURL: store.url)
        let current = ClipRecord(context: database.viewContext)
        current.text = "Current"
        let newerClip = ClipRecord(context: database.viewContext)
        newerClip.text = "Newer"
        let newerScratch = ScratchRecord(context: database.viewContext)
        newerScratch.text = "Newer"
        try database.save()

        // A newer app's write, which this build's records would otherwise restamp on save.
        let newer = KeyVoxDataLayout.version + 1
        for entityName in ["Clip", "Scratch"] {
            let update = NSBatchUpdateRequest(entityName: entityName)
            update.predicate = NSPredicate(format: "text == %@", "Newer")
            update.propertiesToUpdate = ["layoutVersion": newer]
            try database.viewContext.execute(update)
        }

        let reopened = try KeyVoxDatabase(storeURL: store.url)
        XCTAssertEqual(try reopened.viewContext.fetch(ClipRecord.fetchRequest()).map(\.text), ["Current"])
        XCTAssertTrue(try reopened.viewContext.fetch(ScratchRecord.fetchRequest()).isEmpty)
    }
}
