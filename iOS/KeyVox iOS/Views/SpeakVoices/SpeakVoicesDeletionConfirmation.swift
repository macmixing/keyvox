import Foundation

enum SpeakVoicesDeletionConfirmation: DeletionConfirmationItem {
    case sharedTTSModel
    case ttsVoice(AppSettingsStore.TTSVoice)

    var title: String {
        switch self {
        case .sharedTTSModel:
            return String(localized: "Delete Speak Engine?", comment: "Title of the confirmation shown before deleting the KeyVox Speak text-to-speech engine. Speak is a brand name and stays in English.")
        case .ttsVoice:
            return String(localized: "Delete Voice?", comment: "Title of the confirmation shown before deleting a downloaded KeyVox Speak voice.")
        }
    }

    var message: String {
        switch self {
        case .sharedTTSModel:
            return String(localized: "Delete the KeyVox Speak engine and all downloaded voices from this device?", comment: "Message in the confirmation shown before deleting the text-to-speech engine. KeyVox Speak is a brand name and stays in English.")
        case .ttsVoice(let voice):
            return String(localized: "Delete the \(voice.displayName) voice from this device?", comment: "Message in the confirmation shown before deleting a KeyVox Speak voice. The placeholder is the voice name, which stays in English.")
        }
    }

    var confirmTitle: String { DeletionConfirmationButtonTitle.delete }
}
