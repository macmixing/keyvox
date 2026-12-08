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
}
