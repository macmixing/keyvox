import CoreData
import Foundation

/// A stored clip. Its entity and field names are permanent iCloud names.
@objc(ClipRecord)
public final class ClipRecord: LayoutVersionedRecord {
    /// The clips this build can read.
    @nonobjc public class func fetchRequest() -> NSFetchRequest<ClipRecord> {
        readableRecords(entityName: "Clip")
    }

    @NSManaged public var color: String?
    @NSManaged public var createdAt: Date?
    @NSManaged public var id: UUID?
    @NSManaged public var modifiedAt: Date?
    @NSManaged public var shape: String?
    @NSManaged public var starredPosition: NSNumber?
    @NSManaged public var text: String?
    @NSManaged public var unstarredAt: Date?
}
