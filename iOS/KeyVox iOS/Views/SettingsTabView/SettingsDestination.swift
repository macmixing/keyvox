/// A page the Settings tab opens on its navigation stack.
enum SettingsDestination: Hashable {
    case dictation
    case keyboard
    /// Keyboard settings, opened with one of its sections as high on screen as it can go.
    case keyboardSection(KeyboardSettingsSection)
    case keyboardLanguages
    case keyboardToolbar
    case keyVoxSpeak
}
