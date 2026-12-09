import Foundation

public struct StarredClipsSnapshot: Codable, Equatable, Hashable, Sendable {
    public static let currentFormatVersion = 1

    public let formatVersion: Int
    public let clips: [StarredClipSnapshotItem]
    /// Scratch's text, exactly as written.
    public let scratchText: String

    public init(
        formatVersion: Int = StarredClipsSnapshot.currentFormatVersion,
        clips: [StarredClipSnapshotItem],
        scratchText: String
    ) {
        self.formatVersion = formatVersion
        self.clips = Self.deduplicated(clips)
        self.scratchText = scratchText
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let formatVersion = try container.decode(Int.self, forKey: .formatVersion)
        let decodedClips = try container.decode([StarredClipSnapshotItem].self, forKey: .clips)
        let scratchText = try container.decode(String.self, forKey: .scratchText)
        self.init(formatVersion: formatVersion, clips: decodedClips, scratchText: scratchText)
    }

    public init(
        clips: [Clip],
        starredOrder: StarredClipOrder,
        scratchText: String,
        formatVersion: Int = StarredClipsSnapshot.currentFormatVersion
    ) {
        let ordered = starredOrder.orderedClips(from: clips)
        self.init(
            formatVersion: formatVersion,
            clips: ordered.map(StarredClipSnapshotItem.init(clip:)),
            scratchText: scratchText
        )
    }

    public var starredOrder: StarredClipOrder {
        StarredClipOrder(clipIDs: clips.map(\.id))
    }

    /// The snapshot with its clips arranged as `clipIDs` has them (`StarredClipOrder.arranged(as:)`).
    public func arranged(as clipIDs: [UUID]) -> StarredClipsSnapshot {
        let clipsByID = Dictionary(clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return StarredClipsSnapshot(
            formatVersion: formatVersion,
            clips: starredOrder.arranged(as: clipIDs).clipIDs.compactMap { clipsByID[$0] },
            scratchText: scratchText
        )
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion
        case clips
        case scratchText
    }

    private static func deduplicated(_ items: [StarredClipSnapshotItem]) -> [StarredClipSnapshotItem] {
        var seen = Set<UUID>()
        var result: [StarredClipSnapshotItem] = []
        result.reserveCapacity(items.count)
        for item in items where seen.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }
}
