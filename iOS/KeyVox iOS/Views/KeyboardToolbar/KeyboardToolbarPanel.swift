import SwiftUI

/// The text and actions under the Toolbar screen's preview. It always describes the current state:
/// the resting guidance, the selected button with its move and remove actions, a refusal's message,
/// what replacing on a full toolbar asks for, or what letting go of a dragged button would do.
struct KeyboardToolbarPanel: View {
    @ObservedObject var editor: KeyboardToolbarEditor
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
        }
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
            guidance(held.isRequired ? KeyboardToolbarCopy.settingsStays : KeyboardToolbarCopy.releaseToRemove)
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

        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            action(KeyboardToolbarCopy.moveLeftTitle, isEnabled: editor.canMove(button, .left)) {
                editor.move(button, .left)
            }
            action(KeyboardToolbarCopy.moveRightTitle, isEnabled: editor.canMove(button, .right)) {
                editor.move(button, .right)
            }
            if button.isRequired == false {
                action(KeyboardToolbarCopy.removeTitle, isEnabled: true) {
                    editor.remove(button)
                }
            }
        }

        if button.isRequired {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .accessibilityHidden(true)
                guidance(KeyboardToolbarCopy.settingsLockedHint)
            }
        }

        guidance(KeyboardToolbarCopy.dragHint)
    }

    private func action(_ title: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        AppActionButton(
            title: title,
            style: .secondary,
            fillsWidth: true,
            size: .compact,
            isEnabled: isEnabled,
            action: action
        )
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
