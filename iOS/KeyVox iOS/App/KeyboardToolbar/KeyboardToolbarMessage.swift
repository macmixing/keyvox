/// Why the Toolbar screen refused something, which its panel explains until the user's next change
/// or tap.
enum KeyboardToolbarMessage: Equatable {
    /// The microphone was touched, or a button was dropped on it.
    case microphoneStays
    /// A one-space button was dropped on Vibes, which is not beside it.
    case vibesCannotTrade(with: KeyboardToolbarButton)
    /// Settings was pulled off the toolbar.
    case settingsStays

    var text: String {
        switch self {
        case .microphoneStays:
            return KeyboardToolbarCopy.microphoneStays
        case .vibesCannotTrade(let button):
            return KeyboardToolbarCopy.vibesCannotTrade(button.name)
        case .settingsStays:
            return KeyboardToolbarCopy.settingsStays
        }
    }
}
