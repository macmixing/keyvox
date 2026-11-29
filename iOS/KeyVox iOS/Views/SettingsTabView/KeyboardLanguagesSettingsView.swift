import SwiftUI

/// The keyboard's Languages settings, opened from the Languages row of Keyboard settings: the
/// typing languages, then the letter layout of each. With several languages, a video of switching
/// them sits above the cards and a warning line saying how sits below; while the language list is
/// open they follow the languages checked in it, so they are already in place when it closes. Owns
/// the full-screen language list.
struct KeyboardLanguagesSettingsView: View {
    @EnvironmentObject private var settingsStore: AppSettingsStore
    @State private var isLanguageListPresented = false
    /// The languages checked in the open language list, before Done saves them; nil while it is closed.
    @State private var languagesInList: [String]?

    var body: some View {
        let selection = settingsStore.keyboardTypingLanguageSelection
        let showsSwitchHint = languagesInList.map { KeyboardTypingLanguageSelection.switchesLanguages(languageCount: $0.count) }
            ?? selection.switchesLanguages
        AppScrollScreen(additionalTopContentInset: AppScreenContentInset.tabPageTop) {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                if showsSwitchHint {
                    KeyboardLanguageSwitchVideo()
                }
                KeyboardLanguagesCard(selection: selection) {
                    isLanguageListPresented = true
                }
                KeyboardLayoutsCard(selection: selection)
                if showsSwitchHint {
                    InlineWarningRow(text: KeyboardLanguagesSettingsCopy.switchHint, alignmentMode: .centered)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(KeyboardLanguagesSettingsCopy.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $isLanguageListPresented, onDismiss: {
            languagesInList = nil
        }) {
            KeyboardLanguagesScreen(selection: selection, onSelectionChange: { languagesInList = $0 }) {
                isLanguageListPresented = false
            }
        }
    }
}
