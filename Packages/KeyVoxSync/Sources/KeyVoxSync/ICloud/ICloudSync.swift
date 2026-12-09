import CloudKit
import CoreData
import Foundation
import OSLog

/// Syncs a KeyVox database file with the private database of the KeyVox iCloud container.
///
/// Sync runs in its own `NSPersistentCloudKitContainer` on the same file as the main
/// `KeyVoxDatabase` container. It is started while the network is reachable and torn down when the
/// network drops, and the app never reads or writes through it.
///
/// Why two containers: when the app's own context sits on an `NSPersistentCloudKitContainer`, sync
/// work shares that container's store coordinator with the app, so the main thread blocks behind it
/// and the app works poorly offline. Kept apart, the app's container never waits on sync. Changes
/// pass between the two through persistent history: this container exports what the app saved, and
/// the main container merges what this one imported.
public final class ICloudSync: @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.cueit.keyvox.sync", category: "ICloudSync")

    private let storeURL: URL
    private let queue = DispatchQueue(label: "com.cueit.keyvox.sync.icloud")
    private let network: NetworkPathWatcher
    /// Read and written only on `queue`.
    private var container: NSPersistentCloudKitContainer?
    private let accountActivity = ICloudActivityLog()
    /// Logs the running container's events; replaced with each container. Read and written only on `queue`.
    private var containerActivity: ICloudActivityLog?

    public init(storeURL: URL) {
        self.storeURL = storeURL
        network = NetworkPathWatcher(queue: queue)
    }

    /// Starts watching the network; sync runs whenever it is reachable.
    public func start() {
        accountActivity.watchAccount()
        network.start { [weak self] isReachable in
            guard let self else { return }
            Self.logger.notice("Network \(isReachable ? "reachable" : "unreachable")")
            if isReachable {
                startContainer()
            } else {
                stopContainer()
            }
        }
    }

    private func startContainer() {
        guard container == nil, let model = KeyVoxDataLayout.model else { return }
        let options = NSPersistentCloudKitContainerOptions(containerIdentifier: ICloudContainer.identifier)
        options.databaseScope = .private
        let description = KeyVoxStoreDescription.make(storeURL: storeURL)
        description.cloudKitContainerOptions = options

        let container = NSPersistentCloudKitContainer(name: KeyVoxDataLayout.modelName, managedObjectModel: model)
        container.persistentStoreDescriptions = [description]
        let containerActivity = ICloudActivityLog()
        containerActivity.watchEvents()
        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError {
            Self.logger.error("Could not start iCloud sync: \(String(describing: loadError))")
            return
        }
        self.container = container
        self.containerActivity = containerActivity
        Self.logger.notice("Started iCloud sync")

        #if DEBUG
        ICloudSchemaSetup.runOnce(in: container)
        #endif
    }

    private func stopContainer() {
        guard let container else { return }
        let coordinator = container.persistentStoreCoordinator
        for store in coordinator.persistentStores {
            do {
                try coordinator.remove(store)
            } catch {
                Self.logger.error("Could not stop iCloud sync: \(String(describing: error))")
            }
        }
        self.container = nil
        containerActivity = nil
        Self.logger.notice("Stopped iCloud sync")
    }
}
