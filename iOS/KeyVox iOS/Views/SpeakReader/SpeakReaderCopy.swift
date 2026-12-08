import Foundation

/// The Speak-specific wording of the Speak reader's toolbar.
enum SpeakReaderCopy {
    static var copy: String {
        String(localized: "Copy", comment: "VoiceOver label for the button in the full-screen Speak reader that copies the whole transcript.")
    }

    static var hidePlaybackControls: String {
        String(localized: "Hide Playback Controls", comment: "VoiceOver label for the button in the full-screen Speak reader that hides the floating playback controls at the bottom while they are showing. Playback keeps going.")
    }

    static var showPlaybackControls: String {
        String(localized: "Show Playback Controls", comment: "VoiceOver label for the button in the full-screen Speak reader that brings back the floating playback controls at the bottom while they are hidden.")
    }
}
