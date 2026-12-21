import SwiftUI

/// The Speak reader's toolbar button that copies the whole transcript and briefly shows a
/// checkmark while it does.
struct SpeakReaderCopyButton: View {
    /// The copy symbol's size, at which it looks as large as Close's symbol.
    private static let copySymbolSize: CGFloat = 15.9
    /// The checkmark's size, at which it looks as large as Close's symbol.
    private static let checkmarkSymbolSize: CGFloat = 16.5

    let text: String

    @Environment(\.appHaptics) private var appHaptics
    @StateObject private var copyFeedback = CopyFeedbackController()

    var body: some View {
        PageToolbarButton(
            systemImage: copyFeedback.didCopy ? "checkmark" : "doc.on.doc",
            weight: copyFeedback.didCopy ? .bold : .medium,
            size: copyFeedback.didCopy ? Self.checkmarkSymbolSize : Self.copySymbolSize,
            accessibilityLabel: SpeakReaderCopy.copy
        ) {
            copyFeedback.copy(text, appHaptics: appHaptics)
        }
        .animation(.easeInOut(duration: 0.18), value: copyFeedback.didCopy)
    }
}
