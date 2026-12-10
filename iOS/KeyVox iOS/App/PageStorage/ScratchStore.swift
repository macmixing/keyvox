import Combine
import CoreData
import Foundation
import KeyVoxSync
import OSLog

/// Loads the one Scratch page on demand and saves it to the KeyVox database: typing is saved once
/// it pauses (`TypingPauseSave`), and setting the text, as Clear does, is saved right away. Two devices
/// can each create a Scratch before they first sync, so reading takes the newest, and after each
/// merge the older ones are deleted: the newest Scratch wins on every device.
final class ScratchStore: ObservableObject {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "KeyVox", category: "ScratchStore")

    @Published private(set) var text = ""
    /// The text as last saved to the database, which the keyboard's Clips drawer is handed.
    @Published private(set) var savedText = ""
    @Published private(set) var isLoaded = false
    @Published private(set) var loadFailed = false
    @Published private(set) var saveFailed = false

    private let database: AppDatabase
    private var openDatabase: KeyVoxDatabase?
    private var record: ScratchRecord?
    private var merges: AnyCancellable?
    private let typingPauseSave = TypingPauseSave()

    init(database: AppDatabase) {
        self.database = database
    }

    func load() {
        if isLoaded {
            savePendingEdits()
            return
        }

        do {
            if openDatabase == nil {
                let openDatabase = try database.open()
                merges = openDatabase.changesMerged.sink { [weak self] in self?.reloadAfterMerge() }
                self.openDatabase = openDatabase
            }
            try readScratch()
            loadFailed = false
            isLoaded = true
        } catch {
            loadFailed = true
            Self.logger.error("Could not open Scratch: \(error.localizedDescription)")
        }
    }

    /// Sets the text and saves it right away.
    func setText(_ newText: String) {
        guard apply(newText) else { return }
        savePendingEdits()
    }

    /// Sets the text as it is typed, and saves it once typing pauses.
    func editText(_ newText: String) {
        guard apply(newText) else { return }
        typingPauseSave.schedule { [weak self] in self?.savePendingEdits() }
    }

    /// Saves any edit not yet saved, right away.
    func savePendingEdits() {
        typingPauseSave.cancel()
        guard let openDatabase else { return }

        do {
            try openDatabase.save()
            saveFailed = false
            if savedText != text {
                savedText = text
            }
        } catch {
            saveFailed = true
            Self.logger.error("Could not save Scratch: \(error.localizedDescription)")
        }
    }

    /// Puts `newText` in the Scratch record, unsaved; false when there is nothing to change.
    private func apply(_ newText: String) -> Bool {
        guard let context = openDatabase?.viewContext, isLoaded, newText != text else { return false }
        let record = record ?? ScratchRecord(context: context)
        record.text = newText
        record.modifiedAt = .now
        self.record = record
        text = newText
        return true
    }

    private func readScratch() throws {
        guard let context = openDatabase?.viewContext else { return }
        let request = Self.newestFirst()
        request.fetchLimit = 1
        request.shouldRefreshRefetchedObjects = true
        record = try context.fetch(request).first
        let storedText = record?.text ?? ""
        if text != storedText {
            text = storedText
        }
        if savedText != storedText {
            savedText = storedText
        }
    }

    /// Deletes every Scratch older than the newest one.
    private func deleteOlderScratches() throws {
        guard let context = openDatabase?.viewContext else { return }
        let scratches = try context.fetch(Self.newestFirst())
        guard let newest = scratches.first?.modifiedAt else { return }
        let older = scratches.filter { ($0.modifiedAt ?? .distantPast) < newest }
        guard !older.isEmpty else { return }
        older.forEach(context.delete)
        savePendingEdits()
    }

    private static func newestFirst() -> NSFetchRequest<ScratchRecord> {
        let request = ScratchRecord.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \ScratchRecord.modifiedAt, ascending: false)]
        return request
    }

    private func reloadAfterMerge() {
        do {
            try deleteOlderScratches()
            try readScratch()
        } catch {
            Self.logger.error("Could not refresh Scratch: \(error.localizedDescription)")
        }
    }
}
