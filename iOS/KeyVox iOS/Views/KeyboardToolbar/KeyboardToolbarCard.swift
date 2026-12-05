import SwiftUI

/// The Toolbar card of Keyboard settings, which opens `KeyboardToolbarScreen`: built like the
/// Languages card, with a small picture of the user's current toolbar under its description.
struct KeyboardToolbarCard: View {
    @EnvironmentObject private var settingsStore: AppSettingsStore
    @State private var isPhoneDark = true

    var body: some View {
        NavigationLink(value: SettingsDestination.keyboardToolbar) {
            AppCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 12) {
                        SettingsRow(
                            icon: "rectangle.topthird.inset.filled",
                            title: KeyboardToolbarCopy.screenTitle,
                            description: KeyboardToolbarCopy.cardDescription
                        ) {
                            EmptyView()
                        }

                        Image(systemName: "chevron.right")
                            .font(.system(size: 28, weight: .heavy))
                            .foregroundStyle(.yellow)
                            .frame(width: 56)
                    }

                    KeyboardToolbarMiniature(
                        layout: settingsStore.keyboardToolbarLayout,
                        look: KeyboardToolbarLook(theme: settingsStore.keyboardTheme, isDark: isPhoneDark),
                        order: KeyboardToolbarScreenOrder(isLeftHanded: settingsStore.leftHandedKeyboardLayoutEnabled)
                    )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .readsPhoneAppearance(isDark: $isPhoneDark)
    }
}
