import SwiftUI

/// The text and actions under the Toolbar screen's preview. It always describes the current state:
/// the resting guidance, the selected button with its Move row and Remove button or lock line, a
/// refusal's message, what replacing on a full toolbar asks for, in a guided visit's own words
/// when it asked, or what letting go of a dragged button would do. Its text always shows in full.
struct KeyboardToolbarPanel: View {
    @ObservedObject var editor: KeyboardToolbarEditor
    let look: KeyboardToolbarLook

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
            hasEmptySpace: editor.selection == nil && editor.layout.isFull == false
        )
    }

    @ViewBuilder
    private var content: some View {
        if let held = editor.buttonHeldBelowTray {
            guidance(held.isRequired ? KeyboardToolbarCopy.staysOnToolbar(held.name) : KeyboardToolbarCopy.releaseToRemove)
        } else if let replacement = editor.replacement, editor.isReplacementGuided {
            guidance(KeyboardToolbarCopy.guidedReplacePrompt(replacement.name))
            AppActionButton(
                title: KeyboardToolbarCopy.cancelTitle,
                style: .secondary,
                fillsWidth: true,
                height: 42,
                fontSize: 15,
                action: editor.cancelReplacing
            )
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
                KeyboardToolbarRestingGuide(hasEmptySpace: editor.layout.isFull == false)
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

        if button == .microphone {
            KeyboardToolbarMicrophoneStyleRow(
                selectedStyle: editor.layout.microphoneStyle,
                canChooseLargeCircle: editor.canChooseMicrophoneStyle(.largeCircle),
                look: look,
                choose: editor.chooseMicrophoneStyle
            )
        }

        KeyboardToolbarMoveRow(
            canMoveLeft: editor.canMove(button, by: -1),
            canMoveRight: editor.canMove(button, by: 1),
            moveLeft: { editor.move(button, by: -1) },
            moveRight: { editor.move(button, by: 1) }
        )

        if let lockedHint = lockedHint(for: button) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.46))
                    .accessibilityHidden(true)
                Text(lockedHint)
                    .font(.appFont(13, variant: .light))
                    .foregroundStyle(.white.opacity(0.62))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .padding(.bottom, 2)
        } else {
            KeyboardToolbarRemoveButton { editor.remove(button) }
        }
    }

    /// Why a button that always stays cannot be removed; nil for every other button.
    private func lockedHint(for button: KeyboardToolbarButton) -> String? {
        switch button {
        case .settings: return KeyboardToolbarCopy.settingsLockedHint
        case .microphone: return KeyboardToolbarCopy.microphoneLockedHint
        default: return nil
        }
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
