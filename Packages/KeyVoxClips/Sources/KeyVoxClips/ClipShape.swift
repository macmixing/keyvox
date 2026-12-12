public enum ClipShape: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case circle = "circle"
    case square = "square"
    case triangle = "triangle"
    case diamond = "diamond"
    case hexagon = "hexagon"
    case heart = "heart"
    case moon = "moon"
    case bolt = "bolt"
    case drop = "drop"
    case leaf = "leaf"
    case flame = "flame"
    case cloud = "cloud"

    public var id: String {
        rawValue
    }

    public var symbolName: String { outlineSymbolName + ".fill" }

    public var outlineSymbolName: String {
        switch self {
        case .circle:
            return "circle"
        case .square:
            return "square"
        case .triangle:
            return "triangle"
        case .diamond:
            return "diamond"
        case .hexagon:
            return "hexagon"
        case .heart:
            return "heart"
        case .moon:
            return "moon"
        case .bolt:
            return "bolt"
        case .drop:
            return "drop"
        case .leaf:
            return "leaf"
        case .flame:
            return "flame"
        case .cloud:
            return "cloud"
        }
    }
}
