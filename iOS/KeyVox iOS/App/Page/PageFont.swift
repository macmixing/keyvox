import UIKit

/// The typefaces a full-screen page offers: the app's own, the system serif, and the system font,
/// each saved by its raw value. Shared by the KeyVox app and the keyboard extension, whose Clips
/// drawer shows the user's words in the typeface they chose for their pages.
enum PageFont: String, CaseIterable, Identifiable {
    case kanit
    case newYork
    case system

    static let `default`: PageFont = .kanit

    var id: String { rawValue }

    /// The typeface at an exact size, which does not follow the system text size. `kanit` gives
    /// the app's own typeface at a size, which the app and the keyboard each load their own way.
    func uiFont(size: CGFloat, kanit: (CGFloat) -> UIFont) -> UIFont {
        switch self {
        case .kanit:
            return kanit(size)
        case .newYork:
            let systemFont = UIFont.systemFont(ofSize: size)
            guard let descriptor = systemFont.fontDescriptor.withDesign(.serif) else { return systemFont }
            return UIFont(descriptor: descriptor, size: size)
        case .system:
            return .systemFont(ofSize: size)
        }
    }
}
