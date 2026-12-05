import Foundation

/// The wording for the KeyVox Speak voices screen.
enum SpeakVoicesCopy {
    static let screenTitle = String(localized: "Voices", comment: "Title of the full-screen list of KeyVox Speak voices, opened from the Speak Voice card in KeyVox Speak settings.")
    static let chooseAdvice = String(localized: "Tap a voice to use it. Tap play to hear it first.", comment: "Advice under the title of the KeyVox Speak voices screen once a voice is installed. Play refers to the play button next to each voice.")
    static let previewAdvice = String(localized: "Tap play to preview a voice.", comment: "Advice under the title of the KeyVox Speak voices screen while no voice is installed, pointing to the play buttons next to each voice.")
    static let engineFirstAdvice = String(localized: "Install the KeyVox Speak engine first, then you can download voices.", comment: "Shown on the KeyVox Speak card and under the title of the KeyVox Speak voices screen when the engine is not installed. KeyVox Speak is a brand name and stays in English.")
    static let installedHeading = String(localized: "Speak Voices", comment: "Heading over the installed voices on the KeyVox Speak voices screen. Speak is a brand name and stays in English.")
    static let addHeading = String(localized: "Add Voices", comment: "Heading over the voices that can be downloaded on the KeyVox Speak voices screen.")
    static let editTitle = String(localized: "Edit", comment: "Button beside the Speak Voices heading that shows a Delete button on each installed voice.")
    static let doneTitle = String(localized: "Done", comment: "Button that closes the KeyVox Speak voices screen, and the button beside the Speak Voices heading that hides the Delete buttons again.")

    static func downloadLabel(for voice: AppSettingsStore.TTSVoice) -> String {
        String(localized: "Download \(voice.displayName)'s voice", comment: "VoiceOver label for the button that downloads a KeyVox Speak voice. The placeholder is the voice name, which stays in English.")
    }

    static func downloadingLabel(for voice: AppSettingsStore.TTSVoice) -> String {
        String(localized: "Downloading \(voice.displayName)", comment: "VoiceOver label for the progress ring on a KeyVox Speak voice while it downloads. The placeholder is the voice name, which stays in English.")
    }

    static func installingLabel(for voice: AppSettingsStore.TTSVoice) -> String {
        String(localized: "Installing \(voice.displayName)", comment: "VoiceOver label for the progress ring on a KeyVox Speak voice while it installs. The placeholder is the voice name, which stays in English.")
    }
}
