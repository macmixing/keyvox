import CoreGraphics

/// The text sizes the Speak reader offers, smallest to largest.
enum SpeakReaderTextSize: String, CaseIterable, Identifiable {
    case extraSmall
    case small
    case medium
    case large
    case extraLarge

    static let `default`: SpeakReaderTextSize = .medium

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
    var smaller: SpeakReaderTextSize? {
        neighbor(offsetBy: -1)
    }

    /// The next size up; nil at the largest.
    var larger: SpeakReaderTextSize? {
        neighbor(offsetBy: 1)
    }

    private func neighbor(offsetBy offset: Int) -> SpeakReaderTextSize? {
        let sizes = Self.allCases
        guard let index = sizes.firstIndex(of: self),
              sizes.indices.contains(index + offset) else {
            return nil
        }
        return sizes[index + offset]
    }
}
