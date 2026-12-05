import KeyVoxStyleRewrite
import KeyVoxTypingLanguageCatalog
import SwiftUI

/// What the app's pictures of the user's keyboard toolbar are drawn from: the keyboard's colors for
/// the user's theme in the phone's current appearance, the hand setting, the Vibes key's title,
/// and the top letter row of the keyboard the user has.
@MainActor
struct KeyboardToolbarPicture {
    let look: KeyboardToolbarLook
    let order: KeyboardToolbarScreenOrder
    let vibe: KeyboardToolbarVibeTitle
    /// The top row of the letter layout chosen for the language the keyboard last typed in.
    let letterRow: LetterKeyRow?

    init(settingsStore: AppSettingsStore, isPhoneDark: Bool, lastTypingLanguage: String?) {
        look = KeyboardToolbarLook(theme: settingsStore.keyboardTheme, isDark: isPhoneDark)
        order = KeyboardToolbarScreenOrder(isLeftHanded: settingsStore.leftHandedKeyboardLayoutEnabled)
        vibe = KeyboardToolbarVibeTitle(
            title: settingsStore.selectedVibe.displayName,
            showsMark: settingsStore.selectedVibe == .none
        )
        letterRow = settingsStore.keyboardTypingLanguageSelection
            .activeLanguage(lastUsed: lastTypingLanguage)
            .flatMap { KeyboardBundledLetterLayouts.topRow(ofLayout: $0.letterLayout) }
    }
}
