#if DEBUG
import CoreData
import Foundation
import OSLog

/// In development builds, pushes the whole data layout to the iCloud container's Development
/// environment with Core Data's schema setup (`initializeCloudKitSchema`), once for each version of
/// the layout, so no field is missing from iCloud when the schema is deployed to Production.
enum ICloudSchemaSetup {
    private static let logger = Logger(subsystem: "com.cueit.keyvox.sync", category: "ICloudSchema")
    private static let pushedLayoutKey = "KeyVoxSync.PushedICloudSchemaLayout"

    static func runOnce(in container: NSPersistentCloudKitContainer, defaults: UserDefaults = .standard) {
        let layout = fingerprint(of: container.managedObjectModel)
        guard defaults.string(forKey: pushedLayoutKey) != layout else { return }
        do {
            try container.initializeCloudKitSchema(options: [])
            defaults.set(layout, forKey: pushedLayoutKey)
            logger.notice("Pushed the data layout to iCloud")
        } catch {
            logger.error("Could not push the data layout to iCloud: \(error.localizedDescription)")
        }
    }

    /// Identifies a version of the layout by its entities' version hashes.
    static func fingerprint(of model: NSManagedObjectModel) -> String {
        model.entityVersionHashesByName
            .sorted { $0.key < $1.key }
            .map { "\($0.key):\($0.value.base64EncodedString())" }
            .joined(separator: ",")
    }
}
#endif
