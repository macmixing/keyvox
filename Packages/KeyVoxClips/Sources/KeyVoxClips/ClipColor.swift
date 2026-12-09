public enum ClipColor: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case red = "red"
    case orange = "orange"
    case brown = "brown"
    case green = "green"
    case mint = "mint"
    case cyan = "cyan"
    case blue = "blue"
    case purple = "purple"

    public var id: String {
        rawValue
    }
}
