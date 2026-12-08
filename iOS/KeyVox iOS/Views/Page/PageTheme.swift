import SwiftUI

/// The page looks a full-screen page offers: a page color and the text color that goes with it.
enum PageTheme: String, CaseIterable, Identifiable {
    case keyVox
    case night
    case paper
    case sepia

    static let `default`: PageTheme = .keyVox

    var id: String { rawValue }

    var pageColor: Color {
        switch self {
        case .keyVox: return AppTheme.screenBackground
        case .night: return .black
        case .paper: return Color(.sRGB, red: 247.0 / 255.0, green: 243.0 / 255.0, blue: 234.0 / 255.0, opacity: 1)
        case .sepia: return Color(.sRGB, red: 235.0 / 255.0, green: 221.0 / 255.0, blue: 195.0 / 255.0, opacity: 1)
        }
    }

    var textColor: Color {
        switch self {
        case .keyVox: return .white
        case .night: return Color(.sRGB, red: 228.0 / 255.0, green: 228.0 / 255.0, blue: 234.0 / 255.0, opacity: 1)
        case .paper: return AppTheme.screenBackground
        case .sepia: return Color(.sRGB, red: 63.0 / 255.0, green: 46.0 / 255.0, blue: 30.0 / 255.0, opacity: 1)
        }
    }

    /// Whether the page is light, which needs dark status bar content and an outlined scroll
    /// indicator.
    var isLight: Bool {
        switch self {
        case .keyVox, .night: return false
        case .paper, .sepia: return true
        }
    }

    var accessibilityName: String {
        switch self {
        case .keyVox: return PageCopy.keyVoxTheme
        case .night: return PageCopy.nightTheme
        case .paper: return PageCopy.paperTheme
        case .sepia: return PageCopy.sepiaTheme
        }
    }
}
