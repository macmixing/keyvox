import Foundation

/// The wording of the Speak reader and its look panel.
enum SpeakReaderCopy {
    static var close: String {
        String(localized: "Close", comment: "VoiceOver label for the button that closes the full-screen Speak reader.")
    }

    static var copy: String {
        String(localized: "Copy", comment: "VoiceOver label for the button in the full-screen Speak reader that copies the whole transcript.")
    }

    static var readingOptions: String {
        String(localized: "Reading Options", comment: "VoiceOver label for the button in the full-screen Speak reader that opens the panel for text size, theme, font, and line spacing.")
    }

    static var hidePlaybackControls: String {
        String(localized: "Hide Playback Controls", comment: "VoiceOver label for the button in the full-screen Speak reader that hides the floating playback controls at the bottom while they are showing. Playback keeps going.")
    }

    static var showPlaybackControls: String {
        String(localized: "Show Playback Controls", comment: "VoiceOver label for the button in the full-screen Speak reader that brings back the floating playback controls at the bottom while they are hidden.")
    }

    static var smallerText: String {
        String(localized: "Smaller Text", comment: "VoiceOver label for the button in the Speak reader's reading options that makes the text one size smaller.")
    }

    static var largerText: String {
        String(localized: "Larger Text", comment: "VoiceOver label for the button in the Speak reader's reading options that makes the text one size larger.")
    }

    static var keyVoxTheme: String {
        String(localized: "KeyVox Theme", comment: "VoiceOver label for the Speak reader's default theme, white text on the app's dark background. KeyVox is a brand name and stays in English.")
    }

    static var nightTheme: String {
        String(localized: "Night Theme", comment: "VoiceOver label for the Speak reader theme with light text on a black page.")
    }

    static var paperTheme: String {
        String(localized: "Paper Theme", comment: "VoiceOver label for the Speak reader theme with dark text on an off-white page.")
    }

    static var sepiaTheme: String {
        String(localized: "Sepia Theme", comment: "VoiceOver label for the Speak reader theme with brown text on a tan page.")
    }

    /// A typeface's own name, which stays as it is in every language.
    static let kanitFont = "Kanit"

    /// A typeface's own name, which stays as it is in every language.
    static let newYorkFont = "New York"

    static var systemFont: String {
        String(localized: "System", comment: "Font choice in the Speak reader's reading options: the device's standard system font. Shown beside the font names Kanit and New York, so keep it to one short word.")
    }

    static var compactLineSpacing: String {
        String(localized: "Compact Line Spacing", comment: "VoiceOver label for the tightest line spacing choice in the Speak reader's reading options.")
    }

    static var regularLineSpacing: String {
        String(localized: "Regular Line Spacing", comment: "VoiceOver label for the middle line spacing choice in the Speak reader's reading options.")
    }

    static var relaxedLineSpacing: String {
        String(localized: "Relaxed Line Spacing", comment: "VoiceOver label for the loosest line spacing choice in the Speak reader's reading options.")
    }
}
