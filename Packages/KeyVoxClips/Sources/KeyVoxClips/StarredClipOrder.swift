import Foundation

/// The order of the starred clips and Scratch. Scratch has no place in it until it, or a starred
/// clip past it, is moved, and sits after the starred clips until then; once it has a place, it
/// keeps it among them, under `scratchID`, and moves along with the order as any starred clip does.
public struct StarredClipOrder: Codable, Equatable, Hashable, Sendable {
    /// The identifier that stands for Scratch in the order.
    public static let scratchID = UUID(uuidString: "5C2A7C40-0000-4000-8000-000000000000")!

    public private(set) var clipIDs: [UUID]

    public init(clipIDs: [UUID] = []) {
        self.clipIDs = Self.deduplicated(clipIDs)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedIDs = try container.decode([UUID].self, forKey: .clipIDs)
        self.clipIDs = Self.deduplicated(decodedIDs)
    }

    public var count: Int {
        clipIDs.count
    }

    public var isEmpty: Bool {
        clipIDs.isEmpty
    }

    public func isStarred(_ clipID: UUID) -> Bool {
        clipIDs.contains(clipID)
    }

    public func index(of clipID: UUID) -> Int? {
        clipIDs.firstIndex(of: clipID)
    }

    /// The order with Scratch at its place, after the starred clips when it has none.
    public var withScratch: [UUID] {
        clipIDs.contains(Self.scratchID) ? clipIDs : clipIDs + [Self.scratchID]
    }

    /// Scratch's place among the clips `shownIDs` names: how many of them come before it, or nil
    /// when it has no place.
    public func scratchIndex(among shownIDs: Set<UUID>) -> Int? {
        index(of: Self.scratchID).map { clipIDs[..<$0].filter(shownIDs.contains).count }
    }

    /// Stars a clip at the end of the starred clips: just before Scratch when Scratch is last, so
    /// it stays last.
    public mutating func star(_ clipID: UUID) {
        guard !clipIDs.contains(clipID) else { return }
        if clipIDs.last == Self.scratchID {
            clipIDs.insert(clipID, at: clipIDs.count - 1)
        } else {
            clipIDs.append(clipID)
        }
    }

    public func starring(_ clipID: UUID) -> StarredClipOrder {
        var copy = self
        copy.star(clipID)
        return copy
    }

    public mutating func unstar(_ clipID: UUID) {
        remove(clipID)
    }

    public func unstarring(_ clipID: UUID) -> StarredClipOrder {
        var copy = self
        copy.unstar(clipID)
        return copy
    }

    public mutating func remove(_ clipID: UUID) {
        clipIDs.removeAll { $0 == clipID }
    }

    public func removing(_ clipID: UUID) -> StarredClipOrder {
        var copy = self
        copy.remove(clipID)
        return copy
    }

    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let validSourceIndices = source.filter { $0 >= 0 && $0 < clipIDs.count }
        guard !validSourceIndices.isEmpty else { return }

        let clampedDestination = min(max(destination, 0), clipIDs.count)
        let movedItems = validSourceIndices.map { clipIDs[$0] }
        let removedBeforeDestination = validSourceIndices.reduce(0) { count, index in
            index < clampedDestination ? count + 1 : count
        }

        let sourceIndexSet = Set(validSourceIndices)
        var remaining: [UUID] = []
        remaining.reserveCapacity(clipIDs.count - movedItems.count)
        for (index, clipID) in clipIDs.enumerated() where !sourceIndexSet.contains(index) {
            remaining.append(clipID)
        }

        let insertionIndex = clampedDestination - removedBeforeDestination
        remaining.insert(contentsOf: movedItems, at: insertionIndex)
        clipIDs = remaining
    }

    public func moving(fromOffsets source: IndexSet, toOffset destination: Int) -> StarredClipOrder {
        var copy = self
        copy.move(fromOffsets: source, toOffset: destination)
        return copy
    }

    /// Moves a starred clip, or Scratch, to `destinationIndex` in the order with Scratch at its
    /// place (`withScratch`).
    public mutating func move(_ clipID: UUID, toIndex destinationIndex: Int) {
        var ids = withScratch
        guard let currentIndex = ids.firstIndex(of: clipID) else { return }
        ids.remove(at: currentIndex)
        let clampedDestination = min(max(destinationIndex, 0), ids.count)
        ids.insert(clipID, at: clampedDestination)
        self = settled(ids)
    }

    public func moving(_ clipID: UUID, toIndex destinationIndex: Int) -> StarredClipOrder {
        var copy = self
        copy.move(clipID, toIndex: destinationIndex)
        return copy
    }

    /// The same starred clips and Scratch arranged as `clipIDs` has them: the ones it names first,
    /// in its order, then the rest in the order they had. An identifier that is not starred is
    /// left out.
    public func arranged(as clipIDs: [UUID]) -> StarredClipOrder {
        let current = withScratch
        let currentIDs = Set(current)
        let named = Self.deduplicated(clipIDs.filter(currentIDs.contains))
        let namedIDs = Set(named)
        return settled(named + current.filter { !namedIDs.contains($0) })
    }

    public func orderedClips(from clips: [Clip]) -> [Clip] {
        let clipsByID = Dictionary(
            clips.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return clipIDs.compactMap { clipsByID[$0] }
    }

    /// The order `ids` gives, where Scratch keeps no place when it had none and is still last.
    private func settled(_ ids: [UUID]) -> StarredClipOrder {
        guard !clipIDs.contains(Self.scratchID), ids.last == Self.scratchID else {
            return StarredClipOrder(clipIDs: ids)
        }
        return StarredClipOrder(clipIDs: Array(ids.dropLast()))
    }

    private enum CodingKeys: String, CodingKey {
        case clipIDs
    }

    private static func deduplicated(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        var result: [UUID] = []
        result.reserveCapacity(ids.count)
        for id in ids where seen.insert(id).inserted {
            result.append(id)
        }
        return result
    }
}
