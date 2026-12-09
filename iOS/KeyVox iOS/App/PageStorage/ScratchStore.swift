import Combine
import CoreData
import Foundation
import OSLog

/// Loads the one Scratch page on demand and commits each edit to the App Group store.
final class ScratchStore: ObservableObject {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "KeyVox", category: "ScratchStore")

    @Published private(set) var text = ""
    @Published private(set) var isLoaded = false
    @Published private(set) var loadFailed = false
    @Published private(set) var saveFailed = false

    private let storeURL: () -> URL?
    private var persistence: PagePersistence?
    private var record: ScratchRecord?

    init(storeURL: @escaping () -> URL? = { PagePersistence.storeURL() }) {
        self.storeURL = storeURL
    }

    func load() {
        if isLoaded {
            savePendingEdits()
            return
        }

        do {
            if persistence == nil {
                guard let url = storeURL() else { throw PagePersistence.StoreError.appGroupUnavailable }
                let persistence = try PagePersistence(storeURL: url)
                persistence.history.onMerge = { [weak self] in self?.reloadAfterMerge() }
                self.persistence = persistence
            }
            try readScratch()
            loadFailed = false
            isLoaded = true
        } catch {
            loadFailed = true
            Self.logger.error("Could not open Scratch: \(error.localizedDescription)")
        }
    }

    func setText(_ newText: String) {
        guard let context = persistence?.container.viewContext, isLoaded, newText != text else { return }
        let record = record ?? ScratchRecord(context: context)
        record.text = newText
        record.modifiedAt = .now
        self.record = record
        text = newText
        savePendingEdits()
    }

    func savePendingEdits() {
        guard let persistence else { return }

        do {
            let context = persistence.container.viewContext
            if context.hasChanges {
                try context.save()
            }
            saveFailed = false
            persistence.history.mergePendingChanges()
        } catch {
            saveFailed = true
            Self.logger.error("Could not save Scratch: \(error.localizedDescription)")
        }
    }

    private func readScratch() throws {
        guard let context = persistence?.container.viewContext else { return }
        let request = ScratchRecord.fetchRequest()
        request.fetchLimit = 1
        request.sortDescriptors = [NSSortDescriptor(keyPath: \ScratchRecord.modifiedAt, ascending: false)]
        request.shouldRefreshRefetchedObjects = true
        record = try context.fetch(request).first
        let storedText = record?.text ?? ""
        if text != storedText {
            text = storedText
        }
    }

    private func reloadAfterMerge() {
        do {
            try readScratch()
        } catch {
            Self.logger.error("Could not refresh Scratch: \(error.localizedDescription)")
        }
    }
}
