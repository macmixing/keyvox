import Combine
import CoreData
import Foundation
import KeyVoxClips
import KeyVoxSync
import OSLog

/// Loads every clip on demand and saves each change to the KeyVox database: a clip's text as it is
/// typed is saved once typing pauses (`TypingPauseSave`), and every other change right away, along
/// with any typing not yet saved. The clips are published as they are saved. The starring rules
/// come from `StarredClipOrder`, and a new clip's shape and color from `ClipLookAssigner`. A new
/// clip is starred at the end of the starred clips, and each starred clip's place in that order is
/// saved as its starred position. Scratch's place in that order is saved on Scratch, through
/// `ScratchStore`, so the starred clips load with Scratch. An order the keyboard's Clips drawer put the starred clips in is
/// saved when the store loads and when the keyboard says it left one. Two devices reordering
/// offline can give two starred clips the same position, so clips that share one are ordered by
/// their identifiers, and every device shows the same order. An unfamiliar shape uses a display
/// fallback. A clip with an unknown color stays hidden and keeps its stored starred position.
final class ClipStore: ObservableObject {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "KeyVox", category: "ClipStore")

    private static let darwinNotificationCallback: CFNotificationCallback = { _, observer, _, _, _ in
        guard let observer else { return }
        let store = Unmanaged<ClipStore>.fromOpaque(observer).takeUnretainedValue()
        DispatchQueue.main.async { [weak store] in
            store?.load()
        }
    }

    /// Every clip, newest first.
    @Published private(set) var clips: [Clip] = []
    @Published private(set) var starredOrder = StarredClipOrder()
    /// The clips that are not starred, the most recently unstarred first, then the ones never
    /// unstarred, newest first.
    @Published private(set) var unstarredClips: [Clip] = []
    @Published private(set) var isLoaded = false
    @Published private(set) var loadFailed = false
    @Published private(set) var saveFailed = false

    private let database: AppDatabase
    private let scratchStore: ScratchStore
    private let consumeKeyboardOrder: () -> [UUID]?
    private var openDatabase: KeyVoxDatabase?
    private var records: [UUID: ClipRecord] = [:]
    private var scratchPosition: Int?
    private var merges: AnyCancellable?
    private var scratchPositions: AnyCancellable?
    private let typingPauseSave = TypingPauseSave()
    /// Whether a record changed since the clips were last published, or still can: saving an edit
    /// can also bring in what another writer stored for the same clip.
    private var hasUnpublishedChanges = false

    /// - Parameter consumeKeyboardOrder: Takes the order the keyboard's Clips drawer left for the
    ///   starred clips, or gives nil when it left none.
    init(
        database: AppDatabase,
        scratchStore: ScratchStore,
        consumeKeyboardOrder: @escaping () -> [UUID]? = { KeyVoxIPCBridge.consumePendingStarredClipOrder() }
    ) {
        self.database = database
        self.scratchStore = scratchStore
        self.consumeKeyboardOrder = consumeKeyboardOrder
        scratchPositions = scratchStore.$starredPosition.sink { [weak self] position in
            self?.scratchPosition = position
            self?.publishRecords()
        }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            Self.darwinNotificationCallback,
            KeyVoxIPCBridge.Notification.starredClipOrderChanged as CFString,
            nil,
            .deliverImmediately
        )
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque()
        )
    }

    /// The starred clips in the user's order.
    var starredClips: [Clip] {
        starredOrder.orderedClips(from: clips)
    }

    /// Where Scratch sits among the starred clips: at its place, or after them when it has none.
    var scratchPlace: Int {
        let starredClips = starredClips
        return starredOrder.scratchIndex(among: Set(starredClips.map(\.id))) ?? starredClips.count
    }

    func load() {
        if !scratchStore.isLoaded {
            scratchStore.load()
        }
        if isLoaded {
            savePendingEdits()
            applyKeyboardOrder()
            return
        }

        do {
            if openDatabase == nil {
                let openDatabase = try database.open()
                merges = openDatabase.otherWritersChangesMerged.sink { [weak self] in self?.reloadAfterMerge() }
                self.openDatabase = openDatabase
            }
            try readClips()
            loadFailed = false
            isLoaded = true
            applyKeyboardOrder()
        } catch {
            loadFailed = true
            Self.logger.error("Could not open Clips: \(error.localizedDescription)")
        }
    }

    func contains(_ clipID: UUID) -> Bool {
        records[clipID] != nil
    }

    /// Whether the clip is stored with nothing of it left unsaved, so it is kept.
    func hasSaved(_ clipID: UUID) -> Bool {
        contains(clipID) && !saveFailed
    }

    /// A new, unsaved clip with no text, in the next shape and color.
    func draft() -> Clip {
        let look = ClipLookAssigner.nextLook(forExistingClips: clips)
        return Clip(text: "", shape: look.shape, color: look.color)
    }

    /// Saves a clip's text, shape, and color right away. A clip that is not stored yet is created
    /// only once it has text, starred at the end of the starred clips. True when the change was
    /// put in the clip's record and saved.
    @discardableResult
    func save(_ clip: Clip) -> Bool {
        guard apply(clip) else { return false }
        savePendingEdits()
        return !saveFailed
    }

    /// Takes a clip's text as it is typed, as `save(_:)` does, and saves it once typing pauses.
    func edit(_ clip: Clip) {
        guard apply(clip) else { return }
        typingPauseSave.schedule { [weak self] in self?.savePendingEdits() }
    }

    /// Puts a clip's text, shape, and color in its record, unsaved, creating the record once the
    /// clip has text; false when there is nothing to change.
    private func apply(_ clip: Clip) -> Bool {
        guard let context = openDatabase?.viewContext, isLoaded else { return false }

        if let record = records[clip.id] {
            // Editing text or color must not replace a shape from a newer build with the fallback.
            let shapeChanged = ClipShape(storedValue: record.shape) != clip.shape
            guard record.text != clip.text || shapeChanged || record.color != clip.color.rawValue else {
                return false
            }
            record.text = clip.text
            if shapeChanged {
                record.shape = clip.shape.rawValue
            }
            record.color = clip.color.rawValue
            record.modifiedAt = .now
            hasUnpublishedChanges = true
        } else {
            guard !clip.text.isEmpty else { return false }
            let record = ClipRecord(context: context)
            record.id = clip.id
            record.text = clip.text
            record.shape = clip.shape.rawValue
            record.color = clip.color.rawValue
            record.createdAt = clip.createdAt
            record.modifiedAt = clip.modifiedAt
            records[clip.id] = record
            hasUnpublishedChanges = true
            writeStarredOrder(starredOrder.starring(clip.id))
        }
        return true
    }

    func delete(_ clipID: UUID) {
        guard let record = records.removeValue(forKey: clipID) else { return }
        record.managedObjectContext?.delete(record)
        hasUnpublishedChanges = true
        writeStarredOrder(starredOrder.removing(clipID))
        savePendingEdits()
    }

    func star(_ clipID: UUID) {
        guard contains(clipID) else { return }
        writeStarredOrder(starredOrder.starring(clipID))
        savePendingEdits()
    }

    func unstar(_ clipID: UUID) {
        guard let record = records[clipID] else { return }
        if starredOrder.isStarred(clipID) {
            record.unstarredAt = Date()
            hasUnpublishedChanges = true
        }
        writeStarredOrder(starredOrder.unstarring(clipID))
        savePendingEdits()
    }

    func moveStarredClip(_ clipID: UUID, toIndex destinationIndex: Int) {
        let newOrder = starredOrder.moving(clipID, toIndex: destinationIndex)
        guard newOrder != starredOrder else { return }
        writeStarredOrder(newOrder)
        savePendingEdits()
    }

    /// Saves the order the keyboard's Clips drawer left for the starred clips, when it left one.
    private func applyKeyboardOrder() {
        guard let clipIDs = consumeKeyboardOrder() else { return }
        let newOrder = starredOrder.arranged(as: clipIDs)
        guard newOrder != starredOrder else { return }
        writeStarredOrder(newOrder)
        savePendingEdits()
    }

    /// Publishes the clips when a record may have changed and saves any edit not yet saved, right away.
    func savePendingEdits() {
        typingPauseSave.cancel()
        if hasUnpublishedChanges {
            publishRecords()
        }
        guard let openDatabase else { return }

        do {
            try openDatabase.save()
            saveFailed = false
        } catch {
            saveFailed = true
            Self.logger.error("Could not save Clips: \(error.localizedDescription)")
        }
    }

    /// Saves each starred clip's place in `order` as its starred position, and clears it on every
    /// other clip this build shows, and Scratch's place on Scratch. A clip it cannot show is never
    /// in `order`, so its starred position is left as stored.
    private func writeStarredOrder(_ order: StarredClipOrder) {
        let positions = Dictionary(
            order.clipIDs.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        for (clipID, record) in records where Self.clip(from: record, id: clipID) != nil {
            let position = positions[clipID].map { NSNumber(value: $0) }
            if record.starredPosition != position {
                record.starredPosition = position
                hasUnpublishedChanges = true
            }
        }
        scratchStore.setStarredPosition(positions[StarredClipOrder.scratchID])
    }

    private func readClips() throws {
        guard let context = openDatabase?.viewContext else { return }
        // A merge has already changed the records, so they are still to be published if this fails.
        hasUnpublishedChanges = true
        let request = ClipRecord.fetchRequest()
        request.shouldRefreshRefetchedObjects = true
        var records: [UUID: ClipRecord] = [:]
        for record in try context.fetch(request) {
            guard let id = record.id else { continue }
            records[id] = record
        }
        self.records = records
        publishRecords()
    }

    private func publishRecords() {
        hasUnpublishedChanges = openDatabase?.viewContext.hasChanges ?? false
        let stored = records.compactMap { id, record in
            Self.clip(from: record, id: id).map { (clip: $0, starredPosition: record.starredPosition?.intValue) }
        }
        let newClips = stored.map(\.clip).sorted { $0.createdAt > $1.createdAt }
        let scratch = scratchPosition.map { [(StarredClipOrder.scratchID, $0)] } ?? []
        let newOrder = StarredClipOrder(
            clipIDs: (stored.compactMap { item in item.starredPosition.map { (item.clip.id, $0) } } + scratch)
                .sorted { ($0.1, $0.0.uuidString) < ($1.1, $1.0.uuidString) }
                .map(\.0)
        )
        if clips != newClips {
            clips = newClips
        }
        if starredOrder != newOrder {
            starredOrder = newOrder
        }
        let starredIDs = Set(newOrder.clipIDs)
        let newUnstarred = newClips
            .filter { !starredIDs.contains($0.id) }
            .map { (clip: $0, unstarredAt: records[$0.id]?.unstarredAt) }
            .sorted(by: Self.isUnstarredBefore)
            .map(\.clip)
        if unstarredClips != newUnstarred {
            unstarredClips = newUnstarred
        }
    }

    /// Whether `first` comes before `second` among the unstarred clips: the later unstarred one
    /// first, any unstarred one before one never unstarred, and otherwise the newer one first.
    private nonisolated static func isUnstarredBefore(
        _ first: (clip: Clip, unstarredAt: Date?),
        _ second: (clip: Clip, unstarredAt: Date?)
    ) -> Bool {
        switch (first.unstarredAt, second.unstarredAt) {
        case let (firstDate?, secondDate?) where firstDate != secondDate:
            return firstDate > secondDate
        case (.some, nil):
            return true
        case (nil, .some):
            return false
        default:
            return (first.clip.createdAt, first.clip.id.uuidString) > (second.clip.createdAt, second.clip.id.uuidString)
        }
    }

    private static func clip(from record: ClipRecord, id: UUID) -> Clip? {
        guard let color = record.color.flatMap(ClipColor.init(rawValue:)) else {
            return nil
        }
        let createdAt = record.createdAt ?? .distantPast
        return Clip(
            id: id,
            text: record.text ?? "",
            shape: ClipShape(storedValue: record.shape),
            color: color,
            createdAt: createdAt,
            modifiedAt: record.modifiedAt ?? createdAt
        )
    }

    private func reloadAfterMerge() {
        do {
            try readClips()
        } catch {
            Self.logger.error("Could not refresh Clips: \(error.localizedDescription)")
        }
    }
}
