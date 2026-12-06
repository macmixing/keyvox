import SwiftUI

/// The Toolbar card of Keyboard settings, which opens `KeyboardToolbarScreen`: built like the
/// Languages card, with a small picture of the user's current toolbar under its description. While
/// the current update adds a button this device has not shown and that is off the toolbar, a New
/// badge follows the title until the Toolbar screen opens.
struct KeyboardToolbarCard: View {
    @EnvironmentObject private var settingsStore: AppSettingsStore
    @AppStorage(UserDefaultsKeys.App.shownNewKeyboardToolbarButtons, store: SharedPaths.appGroupUserDefaults())
    private var shownNewButtons: String?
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
                            if hasNewButtons {
                                KeyboardToolbarNewBadge()
                            }
                        } trailingContent: {
                            EmptyView()
                        }

                        Image(systemName: "chevron.right")
                            .font(.system(size: 28, weight: .heavy))
                            .foregroundStyle(.yellow)
                            .frame(width: 56)
                    }

                    KeyboardToolbarMiniature(
                        layout: settingsStore.keyboardToolbarLayout,
                        look: KeyboardToolbarLook(theme: settingsStore.keyboardTheme, isDark: isPhoneDark)
                    )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .readsPhoneAppearance(isDark: $isPhoneDark)
    }

    private var hasNewButtons: Bool {
        KeyboardToolbarNewButtons.newButtons(
            added: KeyboardToolbarNewButtons.addedInThisUpdate,
            shownRawValue: shownNewButtons,
            layout: settingsStore.keyboardToolbarLayout
        ).isEmpty == false
    }
}
