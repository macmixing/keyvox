import Combine
import CoreData
import Foundation

/// The main KeyVox database: a plain `NSPersistentContainer` the app always reads and writes,
/// whether or not iCloud sync is running. `ICloudSync` syncs the same file through a separate
/// container; see `ICloudSync` for why the two are kept apart.
@MainActor
public final class KeyVoxDatabase {
    public nonisolated static let fileName = "KeyVoxData.sqlite"

    public enum OpenError: Error {
        case layoutUnavailable
    }

    /// The database file inside `directory`, such as the App Group container.
    public nonisolated static func storeURL(in directory: URL) -> URL {
        directory.appendingPathComponent(fileName)
    }

    public let storeURL: URL
    private let container: NSPersistentContainer
    private let history: PersistentHistoryMerger

    public var viewContext: NSManagedObjectContext { container.viewContext }

    /// Sends after `viewContext` has caught up with the changes saved to the database, its own
    /// saves included.
    public var changesMerged: AnyPublisher<Void, Never> { history.merged }

    /// Sends after changes from another writer, such as an iCloud import, are merged into
    /// `viewContext`, and after `changesMerged`.
    public var otherWritersChangesMerged: AnyPublisher<Void, Never> { history.otherWritersMerged }

    public init(storeURL: URL) throws {
        guard let model = KeyVoxDataLayout.model else { throw OpenError.layoutUnavailable }
        let container = NSPersistentContainer(name: KeyVoxDataLayout.modelName, managedObjectModel: model)
        container.persistentStoreDescriptions = [KeyVoxStoreDescription.make(storeURL: storeURL)]

        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError {
            throw loadError
        }

        container.viewContext.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
        self.storeURL = storeURL
        self.container = container
        history = PersistentHistoryMerger(container: container, tokenFile: HistoryTokenFile(storeURL: storeURL))
        HistoryPurge.run(in: container)
    }

    /// Saves any edits in `viewContext`, then merges changes from other writers that arrived
    /// while it had edits.
    public func save() throws {
        if viewContext.hasChanges {
            try viewContext.save()
        }
        history.mergePendingChanges()
    }
}
