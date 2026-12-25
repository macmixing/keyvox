import Combine
import CoreData
import Foundation
import OSLog

/// Merges transactions written by other writers, such as the iCloud container, into the main
/// container's view context, and saves the token of the last one it merged.
///
/// Those writers save through their own store coordinators, so each transaction is merged as a
/// remote save, which also refreshes the main coordinator's cached copy of every changed row.
/// It merges only while the view context has no unsaved edits, so a refresh never throws one
/// away; changes that arrive during an edit merge on the next save. A merge leaves the context with
/// nothing to save, so the changes after it can merge too. The merge runs on the main
/// actor and is complete when it returns, so the token is saved right after it with no delay.
@MainActor
final class PersistentHistoryMerger {
    private static let logger = Logger(subsystem: "com.cueit.keyvox.sync", category: "HistoryMerge")

    private let viewContext: NSManagedObjectContext
    private let tokenFile: HistoryTokenFile
    private var lastToken: NSPersistentHistoryToken?
    private var hasPendingChanges = false
    private var remoteChanges: AnyCancellable?
    private let mergedSubject = PassthroughSubject<Void, Never>()

    /// Sends after merged changes are in the view context.
    var merged: AnyPublisher<Void, Never> { mergedSubject.eraseToAnyPublisher() }

    init(container: NSPersistentContainer, tokenFile: HistoryTokenFile) {
        let coordinator = container.persistentStoreCoordinator
        viewContext = container.viewContext
        self.tokenFile = tokenFile
        lastToken = tokenFile.read() ?? coordinator.currentPersistentHistoryToken(fromStores: nil)
        remoteChanges = NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange, object: coordinator)
            .sink { @Sendable [weak self] _ in
                // Posted on a background queue, so the closure must not inherit main-actor isolation.
                Task { @MainActor in self?.storeDidChange() }
            }
    }

    func mergePendingChanges() {
        guard hasPendingChanges, !viewContext.hasChanges else { return }
        do {
            let request = NSPersistentHistoryChangeRequest.fetchHistory(after: lastToken)
            let result = try viewContext.execute(request) as? NSPersistentHistoryResult
            let transactions = result?.result as? [NSPersistentHistoryTransaction] ?? []
            Self.logger.debug("Merging \(transactions.count) history transactions")
            for transaction in transactions {
                NSManagedObjectContext.mergeChanges(
                    fromRemoteContextSave: transaction.objectIDNotification().userInfo ?? [:],
                    into: [viewContext]
                )
            }
            hasPendingChanges = false
            if viewContext.hasChanges {
                // Core Data merges another writer's delete as an unsaved delete here, which would
                // hold back later merges and be saved again. The context was clean before the
                // merge, so nothing else is discarded.
                viewContext.rollback()
            }
            if let token = transactions.last?.token {
                save(token)
                mergedSubject.send()
            }
        } catch let error as NSError where error.domain == NSCocoaErrorDomain
            && error.code == NSPersistentHistoryTokenExpiredError {
            // The saved token points into history that was purged. The view context is clean, so
            // it reloads straight from the store and continues from the store's current token.
            save(viewContext.persistentStoreCoordinator?.currentPersistentHistoryToken(fromStores: nil))
            viewContext.refreshAllObjects()
            hasPendingChanges = false
            mergedSubject.send()
        } catch {
            Self.logger.error("Could not merge history: \(String(describing: error))")
        }
    }

    private func storeDidChange() {
        hasPendingChanges = true
        mergePendingChanges()
    }

    private func save(_ token: NSPersistentHistoryToken?) {
        lastToken = token
        tokenFile.write(token)
    }
}
