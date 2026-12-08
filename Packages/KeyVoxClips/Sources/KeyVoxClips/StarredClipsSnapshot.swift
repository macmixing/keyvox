import Foundation

public struct StarredClipsSnapshot: Codable, Equatable, Hashable, Sendable {
    public static let currentFormatVersion = 1

    public let formatVersion: Int
    public let clips: [StarredClipSnapshotItem]

    public init(
        formatVersion: Int = StarredClipsSnapshot.currentFormatVersion,
        clips: [StarredClipSnapshotItem]
    ) {
        self.formatVersion = formatVersion
        self.clips = Self.deduplicated(clips)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let formatVersion = try container.decode(Int.self, forKey: .formatVersion)
        let decodedClips = try container.decode([StarredClipSnapshotItem].self, forKey: .clips)
        self.init(formatVersion: formatVersion, clips: decodedClips)
    }

    public init(
        clips: [Clip],
        starredOrder: StarredClipOrder,
        formatVersion: Int = StarredClipsSnapshot.currentFormatVersion
    ) {
        let ordered = starredOrder.orderedClips(from: clips)
        self.init(
            formatVersion: formatVersion,
            clips: ordered.map(StarredClipSnapshotItem.init(clip:))
        )
    }

    public var starredOrder: StarredClipOrder {
        StarredClipOrder(clipIDs: clips.map(\.id))
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion
        case clips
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
