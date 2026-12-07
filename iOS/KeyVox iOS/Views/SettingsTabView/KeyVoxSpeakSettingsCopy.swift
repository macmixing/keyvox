import Foundation

/// The wording for the KeyVox Speak settings screen and the KeyVox Speak row that opens it.
enum KeyVoxSpeakSettingsCopy {
    static let screenTitle = "KeyVox Speak"
    static let screenDescription = String(localized: "Timeout, engine, and voices for KeyVox Speak.", comment: "Description under the KeyVox Speak row in Settings. KeyVox Speak is a brand name and stays in English.")
    static let speakAnywhereTitle = "Speak Anywhere"
    static let speakAnywhereDescription = String(localized: "Add a quick shortcut to hear copied text anywhere.", comment: "Description under the Speak Anywhere row in KeyVox Speak settings, which opens the steps for adding a shortcut that reads copied text aloud from any app.")
}
