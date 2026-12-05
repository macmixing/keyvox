/// Where a button dragged on the Toolbar screen's preview is, or was let go.
enum KeyboardToolbarDrop: Equatable {
    /// Over the toolbar's spaces, starting at this one.
    case startSpace(Int)
    case microphone
    /// Beside the row.
    case outside
    /// Far enough below the tray to take the button off the toolbar.
    case belowTray
}
