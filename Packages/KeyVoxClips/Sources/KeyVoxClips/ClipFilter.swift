/// Temporary drawer selections. An absent selection accepts every value of that kind.
public struct ClipFilter: Equatable, Sendable {
    public var color: ClipColor?
    public var shape: ClipShape?

    public init(color: ClipColor? = nil, shape: ClipShape? = nil) {
        self.color = color
        self.shape = shape
    }

    public var isActive: Bool { color != nil || shape != nil }

    public func matches(_ look: ClipLook) -> Bool {
        (color == nil || color == look.color) && (shape == nil || shape == look.shape)
    }

    public mutating func toggle(_ color: ClipColor) {
        self.color = self.color == color ? nil : color
    }

    public mutating func toggle(_ shape: ClipShape) {
        self.shape = self.shape == shape ? nil : shape
    }
}
