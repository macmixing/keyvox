import CoreData
import Foundation

/// The primary local store for Scratch and Clips.
final class PagePersistence {
    private static let modelName = "KeyVoxPages"

    /// The model is loaded once and shared by every store that opens the page store, so each
    /// managed object class belongs to exactly one entity description.
    private static let model = Bundle(for: PagePersistence.self)
        .url(forResource: modelName, withExtension: "momd")
        .flatMap(NSManagedObjectModel.init(contentsOf:))

    enum StoreError: Error {
        case appGroupUnavailable
        case modelUnavailable
    }

    static func storeURL(fileManager: FileManager = .default) -> URL? {
        SharedPaths.containerURL(fileManager: fileManager)?
            .appendingPathComponent(modelName)
            .appendingPathExtension("sqlite")
    }

    let container: NSPersistentContainer
    let history: PagePersistentHistory

    init(storeURL: URL) throws {
        guard let model = Self.model else { throw StoreError.modelUnavailable }
        let container = NSPersistentContainer(name: Self.modelName, managedObjectModel: model)
        let description = NSPersistentStoreDescription(url: storeURL)
        description.shouldAddStoreAsynchronously = false
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        container.persistentStoreDescriptions = [description]

        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError {
            throw loadError
        }

        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        self.container = container
        history = PagePersistentHistory(container: container)
    }
}
