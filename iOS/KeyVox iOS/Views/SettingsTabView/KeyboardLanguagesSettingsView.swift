import SwiftUI

/// The keyboard's Languages settings screen, opened from the Languages row of Keyboard settings:
/// the shared keyboard language settings (`KeyboardLanguagesSettingsContent`) on a scrolling page.
struct KeyboardLanguagesSettingsView: View {
    var body: some View {
        AppScrollScreen(additionalTopContentInset: AppScreenContentInset.tabPageTop) {
            KeyboardLanguagesSettingsContent()
        }
        .navigationTitle(KeyboardLanguagesSettingsCopy.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}
