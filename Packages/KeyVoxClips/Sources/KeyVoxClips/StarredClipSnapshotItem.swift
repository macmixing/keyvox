import Foundation

public struct StarredClipSnapshotItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let text: String
    public let shape: ClipShape
    public let color: ClipColor

    public init(
        id: UUID,
        text: String,
        shape: ClipShape,
        color: ClipColor
    ) {
        self.id = id
        self.text = text
        self.shape = shape
        self.color = color
    }

    public init(clip: Clip) {
        self.init(
            id: clip.id,
            text: clip.text,
            shape: clip.shape,
            color: clip.color
        )
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            text: try container.decode(String.self, forKey: .text),
            shape: ClipShape(storedValue: try? container.decode(String.self, forKey: .shape)),
            color: try container.decode(ClipColor.self, forKey: .color)
        )
    }
}
