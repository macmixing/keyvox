import Foundation

enum MainTabDeletionConfirmation: DeletionConfirmationItem {
    case dictationModel(DictationModelID)
    case keyVoxVibesAI
    /// What the KeyVox keyboard learned from the user's typing, in every language or in one.
    case learnedWords(KeyboardTypingMemoryResetScope)

    var title: String {
        switch self {
        case .dictationModel:
            return String(localized: "Delete Dictation Model?", comment: "Title of the confirmation shown before deleting a downloaded dictation model.")
        case .keyVoxVibesAI:
            return String(localized: "Delete KeyVox Vibes AI?", comment: "Title of the confirmation shown before deleting the Vibes AI model. KeyVox Vibes AI is a brand name and stays in English.")
        case .learnedWords(.keyboard):
            return String(localized: "Reset Learned Words?", comment: "Title of the confirmation shown before clearing the words the KeyVox keyboard has learned.")
        case .learnedWords(.allLanguages):
            return String(localized: "Reset Learned Words in All Languages?", comment: "Title of the confirmation shown before clearing the words the KeyVox keyboard has learned in every language it types in.")
        case .learnedWords(.language(let language)):
            let name = KeyboardTypingLanguageName.displayName(for: language)
            return String(localized: "Reset Learned Words in \(name)?", comment: "Title of the confirmation shown before clearing the words the KeyVox keyboard has learned in one language. The placeholder is the language's name, such as English.")
        }
    }

    var message: String {
        switch self {
        case .dictationModel(let modelID):
            return String(localized: "Delete the \(modelID.provider.displayName) model from this device?", comment: "Message in the confirmation shown before deleting a dictation model. The placeholder is the model name, a brand name that stays in English.")
        case .keyVoxVibesAI:
            return String(localized: "Delete KeyVox Vibes AI from this device?", comment: "Message in the confirmation shown before deleting the Vibes AI model. KeyVox Vibes AI is a brand name and stays in English.")
        case .learnedWords(.keyboard):
            return String(localized: "KeyVox will forget the words it learned from your typing and the corrections you undid. Your KeyVox Dictionary isn't affected.", comment: "Message in the confirmation shown before resetting the keyboard's learned words. KeyVox is a brand name and stays in English; Dictionary refers to the app's Dictionary tab.")
        case .learnedWords(.allLanguages):
            return String(localized: "KeyVox will forget the words it learned from your typing in every language and the corrections you undid. Your KeyVox Dictionary isn't affected.", comment: "Message in the confirmation shown before resetting the keyboard's learned words in every language it types in. KeyVox is a brand name and stays in English; Dictionary refers to the app's Dictionary tab.")
        case .learnedWords(.language(let language)):
            let name = KeyboardTypingLanguageName.displayName(for: language)
            return String(localized: "KeyVox will forget the words it learned from your typing in \(name) and the corrections you undid. Your other languages and your KeyVox Dictionary aren't affected.", comment: "Message in the confirmation shown before resetting the keyboard's learned words in one language. The placeholder is the language's name, such as English. KeyVox is a brand name and stays in English; Dictionary refers to the app's Dictionary tab.")
        }
    }

    var confirmTitle: String {
        switch self {
        case .dictationModel, .keyVoxVibesAI:
            DeletionConfirmationButtonTitle.delete
        case .learnedWords:
            DeletionConfirmationButtonTitle.reset
        }
    }
}
