import SwiftUI

/// The Speak reader's top controls: Reading Options, which opens the look panel, the button that
/// hides and shows the dock, then Copy and Close. They float at the top leading corner of the page
/// with no bar behind them, so the text scrolls on past; only the buttons themselves, on a soft
/// patch of the page's color, hide the text directly behind them.
struct SpeakReaderTopBar<LookPanel: View>: View {
    let text: String
    /// The page's text color, which the buttons are drawn in.
    let tint: Color
    /// The page's color, which sits behind the buttons.
    let pageColor: Color
    @Binding var isLookPanelPresented: Bool
    @Binding var showsDock: Bool
    let onClose: () -> Void
    @ViewBuilder let lookPanel: LookPanel

    @Environment(\.appHaptics) private var appHaptics
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var copyFeedback = CopyFeedbackController()

    var body: some View {
        buttons
            .background {
                Capsule()
                    .fill(pageColor)
                    .padding(-SpeakReaderLayout.barBackdropFeather)
                    .blur(radius: SpeakReaderLayout.barBackdropFeather)
            }
            .padding(.leading, SpeakReaderLayout.barSideMargin(for: horizontalSizeClass))
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            barButton(
                systemImage: "textformat.size",
                isHighlighted: isLookPanelPresented,
                accessibilityLabel: SpeakReaderCopy.readingOptions
            ) {
                isLookPanelPresented = true
            }
            .popover(isPresented: $isLookPanelPresented) {
                lookPanel
            }

            barButton(
                systemImage: showsDock ? "rectangle.bottomthird.inset.filled" : "rectangle",
                accessibilityLabel: showsDock ? SpeakReaderCopy.hidePlaybackControls : SpeakReaderCopy.showPlaybackControls
            ) {
                showsDock.toggle()
            }

            barButton(
                systemImage: copyFeedback.didCopy ? "checkmark" : "doc.on.doc",
                weight: copyFeedback.didCopy ? .bold : .medium,
                accessibilityLabel: SpeakReaderCopy.copy
            ) {
                copyFeedback.copy(text, appHaptics: appHaptics)
            }
            .animation(.easeInOut(duration: 0.18), value: copyFeedback.didCopy)

            barButton(
                systemImage: "xmark",
                weight: .semibold,
                accessibilityLabel: SpeakReaderCopy.close,
                action: onClose
            )
        }
    }

    private func barButton(
        systemImage: String,
        weight: Font.Weight = .medium,
        isHighlighted: Bool = false,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: weight))
                .foregroundStyle(tint.opacity(isHighlighted ? 1 : 0.58))
                .frame(width: SpeakReaderLayout.barButtonSize, height: SpeakReaderLayout.barButtonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
