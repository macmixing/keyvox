import SwiftUI
import UIKit

/// A page typeface as the app draws and names it.
extension PageFont {
    /// The typeface at an exact size. The page has its own text sizes, so this one does not
    /// follow the system text size.
    func uiFont(size: CGFloat) -> UIFont {
        uiFont(size: size) { size in
            if let name = AppTypography.resolvedFontName(for: size, variant: .light),
               let font = UIFont(name: name, size: size) {
                return font
            }
            return .systemFont(ofSize: size, weight: .light)
        }
    }

    func font(size: CGFloat) -> Font {
        Font(uiFont(size: size) as CTFont)
    }

    var displayName: String {
        switch self {
        case .kanit: return PageCopy.kanitFont
        case .newYork: return PageCopy.newYorkFont
        case .system: return PageCopy.systemFont
        }
    }
}
