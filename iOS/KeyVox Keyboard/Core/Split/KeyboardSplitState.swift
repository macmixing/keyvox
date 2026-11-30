/// Whether the keyboard is split into two halves, one under each thumb.
///
/// Only the large inner display of an open foldable iPhone in landscape splits the keyboard, as
/// the system keyboard does, partially or fully open alike, and only while the user's Split
/// Keyboard setting is on. There the keyboard is split until the user pinches it together, and
/// stays as the user last left it.
enum KeyboardSplitState: Equatable {
    /// The keyboard cannot split here.
    case unavailable
    /// The keyboard could split here, and the user pinched it together.
    case joined
    /// The keyboard is split.
    case split

    static func resolve(
        display: KeyboardDisplay,
        isLandscape: Bool,
        isEnabled: @autoclosure () -> Bool,
        isActive: @autoclosure () -> Bool
    ) -> KeyboardSplitState {
        // The user's settings are read only where the keyboard could split.
        guard display == .openFoldable, isLandscape, isEnabled() else { return .unavailable }
        return isActive() ? .split : .joined
    }

    /// Whether the keyboard may split here, split now or not.
    var canSplit: Bool {
        self != .unavailable
    }

    var isSplit: Bool {
        self == .split
    }

    /// The state the keys lay out in: the emoji page and the emoji search never split, as the
    /// system's do not.
    func showing(emojiPanel: KeyboardEmojiPanel) -> KeyboardSplitState {
        emojiPanel == .closed ? self : .unavailable
    }
}
