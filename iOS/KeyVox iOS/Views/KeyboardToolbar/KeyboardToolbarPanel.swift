import SwiftUI

/// The text and actions under the Toolbar screen's preview. It always describes the current state:
/// the resting guidance, the selected button with its move and remove actions, a refusal's message,
/// what replacing on a full toolbar asks for, or what letting go of a dragged button would do. Its
/// text always shows in full.
struct KeyboardToolbarPanel: View {
    /// The gap between the arrow and remove buttons, wide enough that a tap meant for one never
    /// lands on another.
    private static let actionSpacing: CGFloat = 28

    @ObservedObject var editor: KeyboardToolbarEditor

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.top, 12)
        .padding(.bottom, 8)
        // New content fades in while the card resizes to fit it.
        .id(state)
        .transition(.opacity)
    }

    /// What the panel shows, so new content fades in when it changes.
    private struct PanelState: Hashable {
        let heldBelowTray: KeyboardToolbarButton?
        let replacement: KeyboardToolbarButton?
        let selection: KeyboardToolbarButton?
        let message: String?
        let hasEmptySpace: Bool
    }

    private var state: PanelState {
        PanelState(
            heldBelowTray: editor.buttonHeldBelowTray,
            replacement: editor.replacement,
            selection: editor.selection,
            message: editor.message?.text,
            hasEmptySpace: editor.layout.isFull == false
        )
    }

    @ViewBuilder
    private var content: some View {
        if let held = editor.buttonHeldBelowTray {
            guidance(held.isRequired ? KeyboardToolbarCopy.staysOnToolbar(held.name) : KeyboardToolbarCopy.releaseToRemove)
        } else if let replacement = editor.replacement {
            HStack(alignment: .top, spacing: 8) {
                guidance(KeyboardToolbarCopy.replacePrompt(replacement.name))
                Button(KeyboardToolbarCopy.cancelTitle) {
                    editor.cancelReplacing()
                }
                .font(.appFont(16))
                .foregroundStyle(.yellow)
                .buttonStyle(.plain)
            }
        } else {
            if let message = editor.message {
                InlineWarningRow(text: message.text)
            }
            if let selection = editor.selection {
                selected(selection)
            } else if editor.message == nil {
                guidance(editor.layout.isFull ? KeyboardToolbarCopy.restingFullHint : KeyboardToolbarCopy.restingHint)
            }
        }
    }

    private func guidance(_ text: String) -> some View {
        Text(text)
            .font(.appFont(15, variant: .light))
            .foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func selected(_ button: KeyboardToolbarButton) -> some View {
        KeyboardToolbarButtonSummary(button: button)

        HStack(spacing: Self.actionSpacing) {
            action(systemImage: "arrow.left", color: .yellow, label: KeyboardToolbarCopy.moveLeftTitle, isEnabled: editor.canMove(button, by: -1)) {
                editor.move(button, by: -1)
            }
            if button.isRequired == false {
                action(systemImage: "xmark.circle.fill", color: .red, label: KeyboardToolbarCopy.removeTitle, isEnabled: true) {
                    editor.remove(button)
                }
            }
            action(systemImage: "arrow.right", color: .yellow, label: KeyboardToolbarCopy.moveRightTitle, isEnabled: editor.canMove(button, by: 1)) {
                editor.move(button, by: 1)
            }
        }
        .frame(maxWidth: .infinity)

        if let lockedHint = lockedHint(for: button) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .accessibilityHidden(true)
                guidance(lockedHint)
            }
        }

        guidance(KeyboardToolbarCopy.dragHint)
    }

    /// Why a button that always stays cannot be removed; nil for every other button.
    private func lockedHint(for button: KeyboardToolbarButton) -> String? {
        switch button {
        case .settings: return KeyboardToolbarCopy.settingsLockedHint
        case .microphone: return KeyboardToolbarCopy.microphoneLockedHint
        default: return nil
        }
    }

    /// A small icon button with a touch area of the system's minimum size.
    private func action(
        systemImage: String,
        color: Color,
        label: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isEnabled == false)
        .opacity(isEnabled ? 1 : 0.3)
        .accessibilityLabel(label)
    }
}

/// A toolbar button's icon in the app's indigo circle beside its name, over its description.
struct KeyboardToolbarButtonSummary: View {
    let button: KeyboardToolbarButton

    var body: some View {
        switch button.icon {
        case .system(let name):
            SettingsRow(icon: name, title: button.name, description: button.buttonDescription) { EmptyView() }
        case .asset(let name):
            SettingsRow(assetIcon: name, title: button.name, description: button.buttonDescription) { EmptyView() }
        }
    }
}
