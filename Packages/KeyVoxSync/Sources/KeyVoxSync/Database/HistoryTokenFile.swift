import CoreData
import Foundation
import OSLog

/// Saves the last merged persistent history token in a file beside the database, so the token and
/// the history it points into always belong to the same store.
struct HistoryTokenFile {
    private static let logger = Logger(subsystem: "com.cueit.keyvox.sync", category: "HistoryToken")

    let url: URL

    init(storeURL: URL) {
        url = storeURL.appendingPathExtension("history-token")
    }

    func read() -> NSPersistentHistoryToken? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSPersistentHistoryToken.self, from: data)
    }

    func write(_ token: NSPersistentHistoryToken?) {
        do {
            guard let token else {
                try? FileManager.default.removeItem(at: url)
                return
            }
            let data = try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
            try data.write(to: url, options: .atomic)
        } catch {
            Self.logger.error("Could not save the history token: \(error.localizedDescription)")
        }
    }
}
