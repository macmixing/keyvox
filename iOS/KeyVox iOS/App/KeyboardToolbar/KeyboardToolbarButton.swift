/// A button the KeyVox keyboard's toolbar offers, in catalog order, each saved by its raw value.
/// The microphone is not one of them: it is always on the toolbar, at its own edge. Shared by the
/// KeyVox app and the keyboard extension.
nonisolated enum KeyboardToolbarButton: String, CaseIterable, Sendable {
    case settings
    case speak
    case dictionary
    case paragraphs
    case lists
    case capsLock
    case vibes

    /// How many of the toolbar's spaces the button takes.
    var spaceCount: Int {
        self == .vibes ? 2 : 1
    }

    /// Whether the button always stays on the toolbar: it can move, but never be removed.
    var isRequired: Bool {
        self == .settings
    }
}
