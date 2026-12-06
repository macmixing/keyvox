/// Why the Toolbar screen refused something, which its panel explains until the user's next change
/// or tap.
enum KeyboardToolbarMessage: Equatable {
    /// A button was dropped over part of this two-space button, which is not beside it.
    case twoSpaceButtonNotBeside(KeyboardToolbarButton)
    /// This button, which always stays, was pulled off the toolbar.
    case staysOnToolbar(KeyboardToolbarButton)

    var text: String {
        switch self {
        case .twoSpaceButtonNotBeside(let button):
            return KeyboardToolbarCopy.twoSpaceButtonNotBeside(button.name)
        case .staysOnToolbar(let button):
            return KeyboardToolbarCopy.staysOnToolbar(button.name)
        }
    }
}
