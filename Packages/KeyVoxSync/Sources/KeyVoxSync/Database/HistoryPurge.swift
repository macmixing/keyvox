import CoreData
import Foundation
import OSLog

/// Deletes persistent history older than 30 days, so the database does not keep growing.
enum HistoryPurge {
    private static let logger = Logger(subsystem: "com.cueit.keyvox.sync", category: "HistoryPurge")
    static let retentionDays = 30

    static func run(in container: NSPersistentContainer, now: Date = .now) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -retentionDays, to: now) else { return }
        let context = container.newBackgroundContext()
        context.perform {
            do {
                try context.execute(NSPersistentHistoryChangeRequest.deleteHistory(before: cutoff))
            } catch {
                logger.error("Could not purge history: \(error.localizedDescription)")
            }
        }
    }
}
