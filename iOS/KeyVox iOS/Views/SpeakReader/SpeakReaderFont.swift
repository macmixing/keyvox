import SwiftUI
import UIKit

/// The typefaces the Speak reader offers: the app's own, the system serif, and the system font.
enum SpeakReaderFont: String, CaseIterable, Identifiable {
    case kanit
    case newYork
    case system

    static let `default`: SpeakReaderFont = .kanit

    var id: String { rawValue }

    /// The typeface at an exact size. The reader has its own text sizes, so this one does not
    /// follow the system text size.
    func uiFont(size: CGFloat) -> UIFont {
        switch self {
        case .kanit:
            if let name = AppTypography.resolvedFontName(for: size, variant: .light),
               let font = UIFont(name: name, size: size) {
                return font
            }
            return .systemFont(ofSize: size, weight: .light)
        case .newYork:
            let systemFont = UIFont.systemFont(ofSize: size)
            guard let descriptor = systemFont.fontDescriptor.withDesign(.serif) else { return systemFont }
            return UIFont(descriptor: descriptor, size: size)
        case .system:
            return .systemFont(ofSize: size)
        }
    }

    func font(size: CGFloat) -> Font {
        Font(uiFont(size: size) as CTFont)
    }

    var displayName: String {
        switch self {
        case .kanit: return SpeakReaderCopy.kanitFont
        case .newYork: return SpeakReaderCopy.newYorkFont
        case .system: return SpeakReaderCopy.systemFont
        }
    }
}
