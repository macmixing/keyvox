import SwiftUI

extension View {
    /// The shortcut guide's navigation bar: an inline bar with no title and no background, and
    /// a close button when the guide can be closed.
    func shortcutSetupNavigationBar(showsCloseButton: Bool, onClose: @escaping () -> Void) -> some View {
        modifier(ShortcutSetupNavigationBar(showsCloseButton: showsCloseButton, onClose: onClose))
    }
}

private struct ShortcutSetupNavigationBar: ViewModifier {
    let showsCloseButton: Bool
    let onClose: () -> Void

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("")
                        .font(.appFont(22))
                }

                if showsCloseButton {
                    if #available(iOS 26.0, *) {
                        ToolbarItem(placement: .topBarTrailing) {
                            closeButton
                        }
                        .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .topBarTrailing) {
                            closeButton
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.58))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Close", comment: "VoiceOver label for the button that closes the dictation shortcut setup."))
    }
}
