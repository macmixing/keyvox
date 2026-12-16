/// Declaration order is the picker order, starting at the microphone side of each row.
public enum ClipShape: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case circle = "circle"
    case square = "square"
    case triangle = "triangle"
    case diamond = "diamond"
    case heart = "heart"
    case moon = "moon"
    case cloud = "cloud"
    case flame = "flame"
    case ghost = "ghost"
    case musicNote = "musicNote"
    case crown = "crown"
    case bolt = "bolt"

    /// A missing or unfamiliar shape should never hide the clip it decorates.
    public init(storedValue: String?) {
        self = storedValue.flatMap(Self.init(rawValue:)) ?? .circle
    }

    public var id: String {
        rawValue
    }
}
