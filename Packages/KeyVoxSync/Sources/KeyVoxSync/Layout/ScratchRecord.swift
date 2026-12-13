import CoreData
import Foundation

/// A stored Scratch page. Its entity and field names are permanent iCloud names.
@objc(ScratchRecord)
public final class ScratchRecord: LayoutVersionedRecord {
    /// The Scratch records this build can read.
    @nonobjc public class func fetchRequest() -> NSFetchRequest<ScratchRecord> {
        readableRecords(entityName: "Scratch")
    }

    @NSManaged public var modifiedAt: Date?
    @NSManaged public var starredPosition: NSNumber?
    @NSManaged public var text: String?
}
