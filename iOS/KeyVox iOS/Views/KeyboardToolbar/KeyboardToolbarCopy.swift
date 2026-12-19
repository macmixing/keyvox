import Foundation

/// The wording of the keyboard Toolbar screen, its button gallery, and the Toolbar card that opens
/// it. Button names, descriptions, and search words are the catalog's
/// (`KeyboardToolbarButton+Catalog`).
enum KeyboardToolbarCopy {
    // MARK: Entry card and screen

    static let screenTitle = String(localized: "Toolbar", comment: "Title of the screen that customizes the row of buttons above the KeyVox keyboard's keys, and of the Keyboard settings card that opens it.")
    static let cardDescription = String(localized: "Choose the buttons above your keys and where they go.", comment: "Description under the Toolbar card in Keyboard settings.")
    static let addButtonTitle = String(localized: "Add a Button", comment: "Title of the card on the Toolbar screen that opens the gallery of keyboard toolbar buttons, and title of that gallery.")
    static let addButtonDescription = String(localized: "Browse every button and see what each one does.", comment: "Description under the Add a Button card on the Toolbar screen.")
    static let resetTitle = String(localized: "Reset to Default", comment: "Button at the bottom of the Toolbar screen that restores the keyboard toolbar KeyVox comes with.")

    // MARK: Panel

    static let restingDragHint = String(localized: "Drag any button to move it.", comment: "First line of the guidance under the picture of the keyboard toolbar on the Toolbar screen, shown while no button is selected.")
    static let restingFullHint = String(localized: "Tap a button to see what it does, nudge it, or remove it.", comment: "Second line of the guidance under the picture of the keyboard toolbar on the Toolbar screen, shown while no button is selected and the toolbar has no empty space. To nudge a button is to move it one space with the arrow buttons.")
    static let restingHint = String(localized: "Tap a button to see what it does or remove it. Tap + to add one.", comment: "Second line of the guidance under the picture of the keyboard toolbar on the Toolbar screen, shown while no button is selected and the toolbar has an empty space. The plus sign is the symbol drawn in each empty space.")
    static let buttonStyleTitle = String(localized: "Button Style", comment: "Title of the card on the Toolbar screen, shown when the Microphone button is selected, that chooses the microphone button's shape and size.")
    static let moveTitle = String(localized: "Move", comment: "Label of the row on the Toolbar screen that holds the left and right arrow buttons moving the selected keyboard toolbar button.")
    static let moveHint = String(localized: "Tap arrows or drag above", comment: "Hint under the Move label on the Toolbar screen: tap the arrow buttons beside it, or drag the button in the picture of the toolbar above, to move the selected keyboard toolbar button.")
    static let moveLeftTitle = String(localized: "Move Left", comment: "VoiceOver label of the left arrow button on the Toolbar screen, and VoiceOver action, that moves the selected keyboard toolbar button one space to the left.")
    static let moveRightTitle = String(localized: "Move Right", comment: "VoiceOver label of the right arrow button on the Toolbar screen, and VoiceOver action, that moves the selected keyboard toolbar button one space to the right.")
    static let removeTitle = String(localized: "Remove", comment: "Button on the Toolbar screen that takes the selected button off the keyboard toolbar.")
    static let settingsLockedHint = String(localized: "Settings doubles as the Cancel button while you dictate or listen, so it always stays on your toolbar.", comment: "Line shown when the Settings button is selected on the Toolbar screen, which cannot be removed: on the keyboard the same button becomes Cancel while the user dictates or KeyVox reads text aloud. Settings is the name of that keyboard toolbar button; Cancel is the name of the button it becomes.")
    static let microphoneLockedHint = String(localized: "The microphone always stays on your toolbar.", comment: "Line shown when the Microphone button is selected on the Toolbar screen, which cannot be removed.")
    static func staysOnToolbar(_ name: String) -> String {
        String(localized: "\(name) always stays on your toolbar.", comment: "Message on the Toolbar screen when the user tries to drag a button that cannot be removed off the keyboard toolbar. The placeholder is the button's name.")
    }
    static let releaseToRemove = String(localized: "Let go to remove.", comment: "Line on the Toolbar screen while the user holds a dragged keyboard toolbar button below the toolbar; lifting the finger removes the button.")
    static func replacePrompt(_ name: String) -> String {
        String(localized: "Your toolbar is full. Tap a button to replace it with \(name).", comment: "Line on the Toolbar screen after the user chose a button to add while the keyboard toolbar has no empty space. The placeholder is the name of the button being added.")
    }
    static func guidedReplacePrompt(_ name: String) -> String {
        String(localized: "Your toolbar is full. Tap a button to replace it with \(name). You can add it back later from \(addButtonTitle).", comment: "Line on the Toolbar screen after the user chose, elsewhere in the app, to add a button while the keyboard toolbar has no empty space. The first placeholder is the name of the button being added. The second is the title of the Add a Button card, where the replaced button can be added back.")
    }
    static let cancelTitle = String(localized: "Cancel", comment: "Button on the Toolbar screen that stops replacing a keyboard toolbar button, leaving the toolbar unchanged.")

    // MARK: Messages

    static func twoSpaceButtonNotBeside(_ name: String) -> String {
        String(localized: "\(name) takes two spaces, so it can only trade places with a button beside it.", comment: "Message on the Toolbar screen when the user drops a button over part of a two-space button that is not next to it. The placeholder is the two-space button's name.")
    }
    static let vibesNeedsRoom = String(localized: "Vibes needs two empty spaces side by side.", comment: "Message in the Add a Button gallery when the two-space Vibes button does not fit the chosen place on the keyboard toolbar. Vibes is a KeyVox feature name and stays in English.")
    static let largeCircleNeedsRoom = String(localized: "Large Circle needs two empty spaces side by side.", comment: "Message in the Button Style card on the Toolbar screen when the two-space Large Circle microphone style does not fit on the keyboard toolbar.")

    // MARK: Gallery

    static let doneTitle = String(localized: "Done", comment: "Button that closes the Add a Button gallery of keyboard toolbar buttons.")
    static let galleryHint = String(localized: "Pick a button for the highlighted space.", comment: "Line under the title of the Add a Button gallery. The highlighted space is the empty place on the keyboard toolbar, outlined above the gallery, where the next button goes.")
    static let galleryFullHint = String(localized: "Your toolbar is full. Pick a button, then choose the one it replaces.", comment: "Line under the title of the Add a Button gallery while the keyboard toolbar has no empty space.")
    static let searchPlaceholder = String(localized: "Search buttons", comment: "Placeholder of the search field in the Add a Button gallery of keyboard toolbar buttons.")
    static let noResults = String(localized: "No buttons found", comment: "Shown in the Add a Button gallery when no keyboard toolbar button matches the search.")
    static let allGroupsTitle = String(localized: "All", comment: "Chip in the Add a Button gallery that shows the keyboard toolbar buttons of every group.")
    static let newTitle = String(localized: "New", comment: "Marks keyboard toolbar buttons that the latest KeyVox update added: a small badge after the Toolbar card's title in Keyboard settings, after the Add a Button card's title, and on each new button in the Add a Button gallery; also the gallery's chip and section heading that show only the new buttons. Keep it as short as possible.")
    static let addToToolbarTitle = String(localized: "Add to Toolbar", comment: "Button in the Add a Button gallery that puts the chosen button on the keyboard toolbar.")
    static let onToolbar = String(localized: "On your toolbar.", comment: "Line in the Add a Button gallery for a button that is already on the keyboard toolbar.")
    static let moveHereTitle = String(localized: "Move Here", comment: "Button in the Add a Button gallery that moves a button already on the keyboard toolbar into the highlighted empty space.")

    // MARK: Notes

    static let suggestionsNote = String(localized: "While you type, word suggestions cover these buttons. The microphone always stays.", comment: "Note on the Toolbar screen, shown while Predictive Text is on: the suggestion bar covers the keyboard toolbar's buttons during typing, and only the microphone button stays visible.")

    // MARK: Reset

    static let resetConfirmationTitle = String(localized: "Reset Toolbar?", comment: "Title of the confirmation shown before restoring the keyboard toolbar KeyVox comes with.")
    static let resetConfirmationMessage = String(localized: "Your toolbar will go back to the buttons KeyVox comes with.", comment: "Message in the confirmation shown before resetting the keyboard toolbar. KeyVox is a brand name and stays in English.")

    // MARK: VoiceOver

    /// A button's name with where it is, such as "Speak, space 2 of 10".
    static func buttonLabel(_ name: String, at numbers: [Int]) -> String {
        if numbers.count == 2 {
            return String(localized: "\(name), spaces \(numbers[0]) and \(numbers[1]) of \(KeyboardToolbarLayout.spaceCount)", comment: "VoiceOver label of a two-space button on the picture of the keyboard toolbar. The placeholders are the button's name, the numbers of the two spaces it takes counted from the left, and how many spaces there are.")
        }
        return String(localized: "\(name), space \(numbers.first ?? 0) of \(KeyboardToolbarLayout.spaceCount)", comment: "VoiceOver label of a button on the picture of the keyboard toolbar. The placeholders are the button's name, the number of its space counted from the left, and how many spaces there are.")
    }
    static func emptySpaceLabel(_ number: Int) -> String {
        String(localized: "Empty space, \(number) of \(KeyboardToolbarLayout.spaceCount)", comment: "VoiceOver label of an empty space on the picture of the keyboard toolbar. The placeholders are the space's number counted from the left and how many spaces there are.")
    }
    static let emptySpaceHint = String(localized: "Double-tap to add a button here.", comment: "VoiceOver hint of an empty space on the picture of the keyboard toolbar.")
    static let clearSearchLabel = String(localized: "Clear", comment: "VoiceOver label of the button that empties the search field in the Add a Button gallery.")
    static let removeFromToolbarTitle = String(localized: "Remove from Toolbar", comment: "VoiceOver action on a button on the picture of the keyboard toolbar that takes it off the toolbar.")
    static func onToolbarLabel(_ name: String) -> String {
        String(localized: "\(name), on your toolbar", comment: "VoiceOver label of a tile in the Add a Button gallery for a button that is already on the keyboard toolbar. The placeholder is the button's name.")
    }
    static func replaceLabel(_ old: String, with new: String) -> String {
        String(localized: "Replace \(old) with \(new)", comment: "VoiceOver label of a button on the picture of the keyboard toolbar while the user chooses which button a new one replaces. The first placeholder is the button that would leave the toolbar, the second the button being added.")
    }
    static func moved(_ name: String, to numbers: [Int]) -> String {
        if numbers.count == 2 {
            return String(localized: "\(name) moved. Now spaces \(numbers[0]) and \(numbers[1]) of \(KeyboardToolbarLayout.spaceCount).", comment: "VoiceOver announcement after a two-space button moved on the keyboard toolbar. The placeholders are the button's name, the numbers of its two spaces counted from the left, and how many spaces there are.")
        }
        return String(localized: "\(name) moved. Now space \(numbers.first ?? 0) of \(KeyboardToolbarLayout.spaceCount).", comment: "VoiceOver announcement after a button moved on the keyboard toolbar. The placeholders are the button's name, the number of its space counted from the left, and how many spaces there are.")
    }
    static func added(_ name: String, to numbers: [Int]) -> String {
        if numbers.count == 2 {
            return String(localized: "\(name) added. Now spaces \(numbers[0]) and \(numbers[1]) of \(KeyboardToolbarLayout.spaceCount).", comment: "VoiceOver announcement after a two-space button was added to the keyboard toolbar. The placeholders are the button's name, the numbers of its two spaces counted from the left, and how many spaces there are.")
        }
        return String(localized: "\(name) added. Now space \(numbers.first ?? 0) of \(KeyboardToolbarLayout.spaceCount).", comment: "VoiceOver announcement after a button was added to the keyboard toolbar. The placeholders are the button's name, the number of its space counted from the left, and how many spaces there are.")
    }
    static func removed(_ name: String) -> String {
        String(localized: "\(name) removed.", comment: "VoiceOver announcement after a button was taken off the keyboard toolbar. The placeholder is the button's name.")
    }
    static func replaced(_ old: String, with new: String) -> String {
        String(localized: "\(old) replaced with \(new).", comment: "VoiceOver announcement after a new button took another button's place on the keyboard toolbar. The first placeholder is the button that left the toolbar, the second the button that was added.")
    }
    static let resetAnnouncement = String(localized: "Toolbar reset.", comment: "VoiceOver announcement after the keyboard toolbar went back to the buttons KeyVox comes with.")
}
