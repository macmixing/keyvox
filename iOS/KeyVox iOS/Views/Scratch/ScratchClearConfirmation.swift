import Foundation

struct ScratchClearConfirmation: DeletionConfirmationItem {
    var title: String {
        String(localized: "Clear Scratch?", comment: "Title of the confirmation shown before clearing all text from KeyVox Scratch. Scratch is a brand name and stays in English.")
    }

    var message: String {
        String(localized: "This will clear all of the text in Scratch.", comment: "Message in the confirmation shown before clearing all text from KeyVox Scratch. Scratch is a brand name and stays in English.")
    }

    var confirmTitle: String { ScratchCopy.clear }
}
