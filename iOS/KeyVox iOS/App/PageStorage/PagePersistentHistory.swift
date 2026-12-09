import Combine
import CoreData
import Foundation
import OSLog

/// Merges transactions from other writers after any pending view-context edits are saved.
final class PagePersistentHistory {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "KeyVox", category: "PageHistory")
    private static let retentionDays = 30

    private let viewContext: NSManagedObjectContext
    private var lastToken: NSPersistentHistoryToken?
    private var hasPendingChanges = false
    private var remoteChanges: AnyCancellable?
    var onMerge: (() -> Void)?

    init(container: NSPersistentContainer) {
        let coordinator = container.persistentStoreCoordinator
        viewContext = container.viewContext
        lastToken = coordinator.currentPersistentHistoryToken(fromStores: nil)
        remoteChanges = NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange, object: coordinator)
            .sink { [weak self] _ in
                Task { @MainActor in self?.storeDidChange() }
            }
        Self.purgeOldHistory(in: container)
    }

    func mergePendingChanges() {
        guard hasPendingChanges, !viewContext.hasChanges else { return }
        do {
            let request = NSPersistentHistoryChangeRequest.fetchHistory(after: lastToken)
            let result = try viewContext.execute(request) as? NSPersistentHistoryResult
            let transactions = result?.result as? [NSPersistentHistoryTransaction] ?? []
            for transaction in transactions {
                viewContext.mergeChanges(fromContextDidSave: transaction.objectIDNotification())
                lastToken = transaction.token
            }
            hasPendingChanges = false
            if !transactions.isEmpty {
                onMerge?()
            }
        } catch let error as NSError where error.domain == NSCocoaErrorDomain
            && error.code == NSPersistentHistoryTokenExpiredError {
            // A long-running process can fall behind history that another writer has pruned.
            // The view context is clean, so it can reload directly from the current store.
            lastToken = viewContext.persistentStoreCoordinator?.currentPersistentHistoryToken(fromStores: nil)
            viewContext.refreshAllObjects()
            hasPendingChanges = false
            onMerge?()
        } catch {
            Self.logger.error("Could not merge page history: \(error.localizedDescription)")
        }
    }

    private func storeDidChange() {
        hasPendingChanges = true
        mergePendingChanges()
    }

    private static func purgeOldHistory(in container: NSPersistentContainer) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -retentionDays, to: .now) else { return }
        let context = container.newBackgroundContext()
        context.perform {
            do {
                try context.execute(NSPersistentHistoryChangeRequest.deleteHistory(before: cutoff))
            } catch {
                Self.logger.error("Could not purge page history: \(error.localizedDescription)")
            }
        }
    }
}
