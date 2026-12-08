import CoreGraphics

/// The text sizes a full-screen page offers, smallest to largest.
enum PageTextSize: String, CaseIterable, Identifiable {
    case extraSmall
    case small
    case medium
    case large
    case extraLarge

    static let `default`: PageTextSize = .medium

    var id: String { rawValue }

    var pointSize: CGFloat {
        switch self {
        case .extraSmall: return 18
        case .small: return 20
        case .medium: return 22
        case .large: return 26
        case .extraLarge: return 30
        }
    }

    /// The next size down; nil at the smallest.
    var smaller: PageTextSize? {
        neighbor(offsetBy: -1)
    }

    /// The next size up; nil at the largest.
    var larger: PageTextSize? {
        neighbor(offsetBy: 1)
    }

    private func neighbor(offsetBy offset: Int) -> PageTextSize? {
        let sizes = Self.allCases
        guard let index = sizes.firstIndex(of: self),
              sizes.indices.contains(index + offset) else {
            return nil
        }
        return sizes[index + offset]
    }
}
