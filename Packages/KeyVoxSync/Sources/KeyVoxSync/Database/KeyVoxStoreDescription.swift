import CoreData
import Foundation

/// The options every container opening a KeyVox database file uses, so the main container and the
/// iCloud container describe the same store the same way.
enum KeyVoxStoreDescription {
    static func make(storeURL: URL) -> NSPersistentStoreDescription {
        let description = NSPersistentStoreDescription(url: storeURL)
        description.shouldAddStoreAsynchronously = false
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        return description
    }
}
