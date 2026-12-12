import Foundation

public struct StarredClipOrder: Codable, Equatable, Hashable, Sendable {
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

    public mutating func star(_ clipID: UUID) {
        guard !clipIDs.contains(clipID) else { return }
        clipIDs.append(clipID)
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

    public mutating func move(_ clipID: UUID, toIndex destinationIndex: Int) {
        guard let currentIndex = clipIDs.firstIndex(of: clipID) else { return }
        clipIDs.remove(at: currentIndex)
        let clampedDestination = min(max(destinationIndex, 0), clipIDs.count)
        clipIDs.insert(clipID, at: clampedDestination)
    }

    public func moving(_ clipID: UUID, toIndex destinationIndex: Int) -> StarredClipOrder {
        var copy = self
        copy.move(clipID, toIndex: destinationIndex)
        return copy
    }

    /// The same starred clips arranged as `clipIDs` has them: the ones it names first, in its
    /// order, then the rest in the order they had. An identifier that is not starred is left out.
    public func arranged(as clipIDs: [UUID]) -> StarredClipOrder {
        let named = StarredClipOrder(clipIDs: clipIDs.filter(isStarred))
        return StarredClipOrder(clipIDs: named.clipIDs + self.clipIDs.filter { !named.isStarred($0) })
    }

    public func orderedClips(from clips: [Clip]) -> [Clip] {
        let clipsByID = Dictionary(
            clips.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return clipIDs.compactMap { clipsByID[$0] }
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
