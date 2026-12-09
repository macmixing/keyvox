import CoreData
import Foundation

/// A record that stores the layout version it was last written with, and is read only by builds
/// that understand that version.
public class LayoutVersionedRecord: NSManagedObject {
    @NSManaged public var layoutVersion: Int64

    /// Records this build can read: those written with its layout version or an older one.
    static func readableRecords<Record: NSManagedObject>(entityName: String) -> NSFetchRequest<Record> {
        let request = NSFetchRequest<Record>(entityName: entityName)
        request.predicate = NSPredicate(format: "%K <= %lld", "layoutVersion", KeyVoxDataLayout.version)
        return request
    }

    public override func willSave() {
        super.willSave()
        if !isDeleted, layoutVersion != KeyVoxDataLayout.version {
            layoutVersion = KeyVoxDataLayout.version
        }
    }
}
