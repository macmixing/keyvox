/// A button the KeyVox keyboard's toolbar offers, in catalog order, each saved by its raw value.
/// Shared by the KeyVox app and the keyboard extension.
nonisolated enum KeyboardToolbarButton: String, CaseIterable, Sendable {
    case settings
    case speak
    case dictionary
    case paragraphs
    case lists
    case capsLock
    case vibes
    case microphone

    /// How many of the toolbar's spaces the button takes.
    var spaceCount: Int {
        switch self {
        case .vibes, .microphone: return 2
        default: return 1
        }
    }

    /// Whether the button always stays on the toolbar: it can move, but never be removed.
    var isRequired: Bool {
        self == .settings || self == .microphone
    }
}
