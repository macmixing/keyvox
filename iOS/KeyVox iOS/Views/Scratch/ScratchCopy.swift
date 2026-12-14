import Foundation

enum ScratchCopy {
    static var pageName: String {
        String(localized: "KeyVox Scratch", comment: "Accessibility name of the Scratch editing page. KeyVox Scratch is a brand name and stays in English.")
    }

    static var toolbarName: String {
        String(localized: "Scratch", comment: "Accessibility label for the Home toolbar button that opens KeyVox Scratch. Scratch is a brand name and stays in English.")
    }

    static var clear: String {
        String(localized: "Clear", comment: "Toolbar and confirmation button that clear all text from KeyVox Scratch.")
    }

    static var loadError: String {
        String(localized: "Couldn’t open Scratch.", comment: "Shown when the saved text for KeyVox Scratch cannot be opened. Scratch is a brand name and stays in English.")
    }

    static var saveError: String {
        String(localized: "Scratch changes aren’t saved.", comment: "Shown when an edit to KeyVox Scratch could not be saved yet. Scratch is a brand name and stays in English.")
    }

    static func words(_ count: Int) -> String {
        if count == 1 {
            return String(localized: "\(count) word", comment: "Singular word count on the Scratch page. The placeholder is the number of words.")
        }
        return String(localized: "\(count) words", comment: "Word count on the Scratch page for zero or multiple words. The placeholder is the number of words.")
    }

    static func characters(_ count: Int) -> String {
        if count == 1 {
            return String(localized: "\(count) character", comment: "Singular character count on the Scratch page. The placeholder is the number of characters.")
        }
        return String(localized: "\(count) characters", comment: "Character count on the Scratch page for zero or multiple characters. The placeholder is the number of characters.")
    }
}
