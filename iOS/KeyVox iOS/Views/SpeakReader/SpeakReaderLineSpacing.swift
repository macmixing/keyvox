import UIKit

/// The line spacings the Speak reader offers, tightest to loosest.
enum SpeakReaderLineSpacing: String, CaseIterable, Identifiable {
    case compact
    case regular
    case relaxed

    static let `default`: SpeakReaderLineSpacing = .regular

    var id: String { rawValue }

    /// The line height this spacing aims for in a typeface, as a multiple of the text size. The
    /// app's own typeface is taller than the system ones, so it starts higher.
    func lineHeightMultiple(for font: SpeakReaderFont) -> CGFloat {
        switch (self, font) {
        case (.compact, .kanit): return 1.5
        case (.regular, .kanit): return 1.65
        case (.relaxed, .kanit): return 1.85
        case (.compact, .newYork), (.compact, .system): return 1.35
        case (.regular, .newYork), (.regular, .system): return 1.5
        case (.relaxed, .newYork), (.relaxed, .system): return 1.7
        }
    }

    /// The space to add between lines to reach that line height, which is never less than the
    /// typeface's own.
    func addedSpacing(for font: SpeakReaderFont, textSize: SpeakReaderTextSize) -> CGFloat {
        let pointSize = textSize.pointSize
        let naturalLineHeight = font.uiFont(size: pointSize).lineHeight
        return max(0, lineHeightMultiple(for: font) * pointSize - naturalLineHeight)
    }

    var accessibilityName: String {
        switch self {
        case .compact: return SpeakReaderCopy.compactLineSpacing
        case .regular: return SpeakReaderCopy.regularLineSpacing
        case .relaxed: return SpeakReaderCopy.relaxedLineSpacing
        }
    }
}
