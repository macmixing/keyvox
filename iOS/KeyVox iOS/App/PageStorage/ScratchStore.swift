import Combine
import CoreData
import Foundation
import KeyVoxSync
import OSLog

/// Loads the one Scratch page on demand and saves it to the KeyVox database: typing is saved once
/// it pauses (`TypingPauseSave`), and setting the text, as Clear does, is saved right away. Two devices
/// can each create a Scratch before they first sync, so reading takes the newest, and after each
/// merge every other one is deleted: the newest Scratch wins on every device, ties broken by what
/// every device stores the same (`newestFirst`), and one equal to it on all of those is kept. Scratch's place among the starred clips is kept on
/// it too, which `ClipStore` sets and saves.
final class ScratchStore: ObservableObject {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "KeyVox", category: "ScratchStore")

    @Published private(set) var text = ""
    /// The text as last saved to the database, which the keyboard's Clips drawer is handed.
    @Published private(set) var savedText = ""
    /// Scratch's place among the starred clips, or nil when it has none (`StarredClipOrder`).
    @Published private(set) var starredPosition: Int?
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

    /// Puts Scratch's place among the starred clips in its record, unsaved. A Scratch not stored
    /// yet is created for it with no text, older than any other, so a Scratch written on another
    /// device wins over it.
    func setStarredPosition(_ position: Int?) {
        guard let context = openDatabase?.viewContext, isLoaded, position != starredPosition else { return }
        let record = record ?? ScratchRecord(context: context)
        if record.modifiedAt == nil {
            record.text = ""
            record.modifiedAt = .distantPast
        }
        record.starredPosition = position.map { NSNumber(value: $0) }
        self.record = record
        starredPosition = position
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
        let storedPosition = record?.starredPosition?.intValue
        if starredPosition != storedPosition {
            starredPosition = storedPosition
        }
        if text != storedText {
            text = storedText
        }
        if savedText != storedText {
            savedText = storedText
        }
    }

    /// Deletes every Scratch that differs from the first in `newestFirst` order. One that ties with
    /// it on every key is kept, since the two have no order every device agrees on, and each device
    /// could otherwise delete the one the other kept.
    private func deleteOtherScratches() throws {
        guard let context = openDatabase?.viewContext else { return }
        let scratches = try context.fetch(Self.newestFirst())
        guard let kept = scratches.first else { return }
        let others = scratches.dropFirst().filter { !Self.tie($0, kept) }
        guard !others.isEmpty else { return }
        others.forEach(context.delete)
        savePendingEdits()
    }

    /// Whether two Scratches are equal on every key `newestFirst` orders them by.
    private static func tie(_ first: ScratchRecord, _ second: ScratchRecord) -> Bool {
        first.modifiedAt == second.modifiedAt
            && first.starredPosition == second.starredPosition
            && first.text == second.text
    }

    /// The newest first, ties broken by the starred position and then the text, which every device
    /// stores the same, so every device keeps the same one.
    private static func newestFirst() -> NSFetchRequest<ScratchRecord> {
        let request = ScratchRecord.fetchRequest()
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \ScratchRecord.modifiedAt, ascending: false),
            NSSortDescriptor(keyPath: \ScratchRecord.starredPosition, ascending: false),
            NSSortDescriptor(keyPath: \ScratchRecord.text, ascending: false),
        ]
        return request
    }

    private func reloadAfterMerge() {
        do {
            try deleteOtherScratches()
            try readScratch()
        } catch {
            Self.logger.error("Could not refresh Scratch: \(error.localizedDescription)")
        }
    }
}
