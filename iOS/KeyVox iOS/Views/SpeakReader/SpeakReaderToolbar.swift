import SwiftUI

extension View {
    /// The Speak reader's navigation toolbar: an inline bar with no title and no background, with
    /// Reading Options, which opens the look panel, the button that hides and shows the dock, and
    /// Copy as leading items and Close as the trailing item. The system places the items on each
    /// device.
    func speakReaderToolbar<LookPanel: View>(
        text: String,
        tint: Color,
        isLookPanelPresented: Binding<Bool>,
        showsDock: Binding<Bool>,
        onClose: @escaping () -> Void,
        @ViewBuilder lookPanel: () -> LookPanel
    ) -> some View {
        modifier(
            SpeakReaderToolbar(
                text: text,
                tint: tint,
                isLookPanelPresented: isLookPanelPresented,
                showsDock: showsDock,
                onClose: onClose,
                lookPanel: lookPanel()
            )
        )
    }
}

private struct SpeakReaderToolbar<LookPanel: View>: ViewModifier {
    let text: String
    /// The page's text color, which the buttons are drawn in.
    let tint: Color
    @Binding var isLookPanelPresented: Bool
    @Binding var showsDock: Bool
    let onClose: () -> Void
    let lookPanel: LookPanel

    @Environment(\.appHaptics) private var appHaptics
    @StateObject private var copyFeedback = CopyFeedbackController()

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("")
                        .font(.appFont(22))
                }

                item(placement: .topBarLeading) {
                    lookButton
                }

                item(placement: .topBarLeading) {
                    dockButton
                }

                item(placement: .topBarLeading) {
                    copyButton
                }

                item(placement: .topBarTrailing) {
                    closeButton
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }

    /// One toolbar item that keeps its own plain look instead of the system's shared background.
    @ToolbarContentBuilder
    private func item<ItemContent: View>(
        placement: ToolbarItemPlacement,
        @ViewBuilder content: () -> ItemContent
    ) -> some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: placement) {
                content()
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) {
                content()
            }
        }
    }

    private var lookButton: some View {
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
    }

    private var dockButton: some View {
        barButton(
            systemImage: showsDock ? "rectangle.bottomthird.inset.filled" : "rectangle",
            accessibilityLabel: showsDock ? SpeakReaderCopy.hidePlaybackControls : SpeakReaderCopy.showPlaybackControls
        ) {
            showsDock.toggle()
        }
    }

    private var copyButton: some View {
        barButton(
            systemImage: copyFeedback.didCopy ? "checkmark" : "doc.on.doc",
            weight: copyFeedback.didCopy ? .bold : .medium,
            accessibilityLabel: SpeakReaderCopy.copy
        ) {
            copyFeedback.copy(text, appHaptics: appHaptics)
        }
        .animation(.easeInOut(duration: 0.18), value: copyFeedback.didCopy)
    }

    private var closeButton: some View {
        barButton(
            systemImage: "xmark",
            weight: .semibold,
            accessibilityLabel: SpeakReaderCopy.close,
            action: onClose
        )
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
