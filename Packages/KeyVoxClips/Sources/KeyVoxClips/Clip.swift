import Foundation

public struct Clip: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var text: String
    public var shape: ClipShape
    public var color: ClipColor
    public let createdAt: Date
    public var modifiedAt: Date

    public init(
        id: UUID = UUID(),
        text: String,
        shape: ClipShape,
        color: ClipColor,
        createdAt: Date = Date(),
        modifiedAt: Date? = nil
    ) {
        self.id = id
        self.text = text
        self.shape = shape
        self.color = color
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt ?? createdAt
    }
}
