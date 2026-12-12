import Foundation

public struct StarredClipsSnapshot: Codable, Equatable, Hashable, Sendable {
    public static let currentFormatVersion = 1

    public let formatVersion: Int
    public let clips: [StarredClipSnapshotItem]
    /// Scratch's text, exactly as written.
    public let scratchText: String
    /// Scratch's place among the clips: how many come before it, or nil when it has no place and
    /// sits after them (`StarredClipOrder`).
    public let scratchIndex: Int?

    public init(
        formatVersion: Int = StarredClipsSnapshot.currentFormatVersion,
        clips: [StarredClipSnapshotItem],
        scratchText: String,
        scratchIndex: Int? = nil
    ) {
        self.formatVersion = formatVersion
        self.clips = Self.deduplicated(clips)
        self.scratchText = scratchText
        self.scratchIndex = scratchIndex
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let formatVersion = try container.decode(Int.self, forKey: .formatVersion)
        let decodedClips = try container.decode([StarredClipSnapshotItem].self, forKey: .clips)
        let scratchText = try container.decode(String.self, forKey: .scratchText)
        let scratchIndex = try container.decodeIfPresent(Int.self, forKey: .scratchIndex)
        self.init(formatVersion: formatVersion, clips: decodedClips, scratchText: scratchText, scratchIndex: scratchIndex)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(formatVersion, forKey: .formatVersion)
        try container.encode(clips, forKey: .clips)
        try container.encode(scratchText, forKey: .scratchText)
        try container.encodeIfPresent(scratchIndex, forKey: .scratchIndex)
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
            scratchText: scratchText,
            scratchIndex: starredOrder.scratchIndex(among: Set(ordered.map(\.id)))
        )
    }

    /// Where Scratch sits among the clips: at its place, or after them when it has none.
    public var scratchPlace: Int {
        min(scratchIndex ?? clips.count, clips.count)
    }

    /// The text of what comes first: Scratch's when it does, otherwise the first clip's.
    public var firstText: String {
        scratchPlace == 0 ? scratchText : clips[0].text
    }

    public var starredOrder: StarredClipOrder {
        var clipIDs = clips.map(\.id)
        if scratchIndex != nil {
            clipIDs.insert(StarredClipOrder.scratchID, at: scratchPlace)
        }
        return StarredClipOrder(clipIDs: clipIDs)
    }

    /// The snapshot with its clips and Scratch arranged as `clipIDs` has them
    /// (`StarredClipOrder.arranged(as:)`).
    public func arranged(as clipIDs: [UUID]) -> StarredClipsSnapshot {
        let clipsByID = Dictionary(clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let order = starredOrder.arranged(as: clipIDs)
        return StarredClipsSnapshot(
            formatVersion: formatVersion,
            clips: order.clipIDs.compactMap { clipsByID[$0] },
            scratchText: scratchText,
            scratchIndex: order.scratchIndex(among: Set(clipsByID.keys))
        )
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion
        case clips
        case scratchText
        case scratchIndex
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
