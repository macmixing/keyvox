public struct ClipLook: Codable, Equatable, Hashable, Sendable {
    public let shape: ClipShape
    public let color: ClipColor

    public init(shape: ClipShape, color: ClipColor) {
        self.shape = shape
        self.color = color
    }
}
