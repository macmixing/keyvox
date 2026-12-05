/// The shape and width of the toolbar's microphone button, saved with the layout.
/// Shared by the KeyVox app and the keyboard extension.
nonisolated enum KeyboardToolbarMicrophoneStyle: String, CaseIterable, Sendable {
    case largeCircle
    case smallCircle
    case square

    /// How many of the toolbar's spaces the microphone takes in this style.
    var spaceCount: Int {
        switch self {
        case .largeCircle: return 2
        case .smallCircle, .square: return 1
        }
    }
}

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

    /// How many of the toolbar's spaces the button takes for a given microphone style.
    func spaceCount(microphoneStyle: KeyboardToolbarMicrophoneStyle) -> Int {
        switch self {
        case .vibes: return 2
        case .microphone: return microphoneStyle.spaceCount
        default: return 1
        }
    }

    var spaceCount: Int {
        spaceCount(microphoneStyle: .largeCircle)
    }

    /// Whether the button always stays on the toolbar: it can move, but never be removed.
    var isRequired: Bool {
        self == .settings || self == .microphone
    }
}
