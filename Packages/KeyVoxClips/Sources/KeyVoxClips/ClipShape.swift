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

    public var symbolName: String {
        switch self {
        case .circle:
            return "circle.fill"
        case .square:
            return "square.fill"
        case .triangle:
            return "triangle.fill"
        case .diamond:
            return "diamond.fill"
        case .hexagon:
            return "hexagon.fill"
        case .heart:
            return "heart.fill"
        case .moon:
            return "moon.fill"
        case .bolt:
            return "bolt.fill"
        case .drop:
            return "drop.fill"
        case .leaf:
            return "leaf.fill"
        case .flame:
            return "flame.fill"
        case .cloud:
            return "cloud.fill"
        }
    }
}
