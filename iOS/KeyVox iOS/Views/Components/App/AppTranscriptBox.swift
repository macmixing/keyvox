import SwiftUI

/// The transcript box inside a Home card, shared by the Speak Copied Text and Latest
/// Transcription cards: selectable text that scrolls past its tallest size behind the tinted
/// scroll indicator, over a row of buttons. Copy is always there; Full Screen and Close show
/// only when their actions are given.
struct AppTranscriptBox: View {
    private enum Layout {
        static let maximumTextHeight: CGFloat = 300
        static let textInsets = EdgeInsets(top: 16, leading: 16, bottom: 8, trailing: 20)
        static let edgeFadeLength: CGFloat = 22
        static let actionRowInsets = EdgeInsets(top: 4, leading: 8, bottom: 8, trailing: 8)
        static let actionSpacing: CGFloat = 8
    }

    let text: String
    /// Opens the transcript full screen; nil leaves the button out.
    var onFullScreen: (() -> Void)? = nil
    /// Closes the transcript; nil leaves the button out.
    var onClose: (() -> Void)? = nil

    @Environment(\.appHaptics) private var appHaptics
    @StateObject private var copyFeedback = CopyFeedbackController()

    var body: some View {
        VStack(spacing: 0) {
            AppTintedScrollView(
                contentInsets: Layout.textInsets,
                minimumHeight: 0,
                maximumHeight: Layout.maximumTextHeight,
                edgeFadeLength: Layout.edgeFadeLength
            ) {
                Text(text)
                    .font(.appFont(18, variant: .light))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
            }

            actionRow
        }
        .appTranscriptSurface()
    }

    private var actionRow: some View {
        HStack(alignment: .center, spacing: Layout.actionSpacing) {
            if let onFullScreen {
                AppRoundIconButton(
                    systemImage: "arrow.up.left.and.arrow.down.right",
                    accessibilityLabel: String(localized: "Full Screen", comment: "VoiceOver label for the button in the Home tab Speak Copied Text transcript box that opens the transcript in the full-screen reader."),
                    action: onFullScreen
                )
            }

            if let onClose {
                AppRoundIconButton(
                    systemImage: "xmark",
                    accessibilityLabel: String(localized: "Close", comment: "VoiceOver label for the button in the Home tab Speak Copied Text transcript box that collapses the transcript."),
                    action: onClose
                )
            }

            Spacer(minLength: 0)

            AppActionButton(
                title: String(localized: "Copy", comment: "Button in a Home tab transcript box that copies the text shown in it."),
                systemImage: copyFeedback.didCopy ? "checkmark" : "doc.on.doc",
                systemImageColor: copyFeedback.didCopy ? .black : nil,
                systemImageWeight: copyFeedback.didCopy ? .black : .regular,
                style: .primary,
                minWidth: 84,
                size: .compact,
                fontSize: 15
            ) {
                copyFeedback.copy(text, appHaptics: appHaptics)
            }
        }
        .padding(Layout.actionRowInsets)
    }
}
