import SwiftUI

/// The Speak reader's toolbar button that copies the whole transcript and briefly shows a
/// checkmark while it does.
struct SpeakReaderCopyButton: View {
    let text: String

    @Environment(\.appHaptics) private var appHaptics
    @StateObject private var copyFeedback = CopyFeedbackController()

    var body: some View {
        PageToolbarButton(
            systemImage: copyFeedback.didCopy ? "checkmark" : "doc.on.doc",
            weight: copyFeedback.didCopy ? .bold : .medium,
            accessibilityLabel: SpeakReaderCopy.copy
        ) {
            copyFeedback.copy(text, appHaptics: appHaptics)
        }
        .animation(.easeInOut(duration: 0.18), value: copyFeedback.didCopy)
    }
}
