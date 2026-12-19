import Foundation

/// The wording of the Clips drawer, the clip editor, Scratch's Add button, and the Clip saved card.
enum ClipsCopy {
    static var drawerButton: String {
        String(localized: "Clips", comment: "VoiceOver label for the KeyVox Scratch toolbar button that opens the KeyVox Clips drawer. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var newClip: String {
        String(localized: "New Clip", comment: "Button at the top of the KeyVox Clips drawer that opens a blank clip to write. A clip is one saved piece of text in KeyVox Clips. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var scratch: String {
        String(localized: "Scratch", comment: "Name on the Scratch tile of the KeyVox Clips drawer, which goes back to the user's KeyVox Scratch page. Scratch is a KeyVox feature name and stays in English.")
    }

    static var emptyDrawer: String {
        String(localized: "Scratch it. Clip it. Use it.", comment: "Shown in the KeyVox Clips drawer when there are no clips yet: a short slogan for writing in KeyVox Scratch, saving the text as a clip, and using it. Scratch, Clip, and Clips are KeyVox brand names and stay in English.")
    }

    static var addClip: String {
        String(localized: "Add to Clips", comment: "VoiceOver label for the button on the KeyVox Scratch page that saves the page's text as a new clip in KeyVox Clips. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    /// How guidance names Scratch's Add button on screen, by the symbol the button shows. VoiceOver
    /// hears the button's name (`addClip`) in its place.
    static let addSymbol = "+"

    static var addClipsToKeyboard: String {
        String(localized: "Add Clips to Your Keyboard", comment: "Button in the Scratch and Clips introduction and in the KeyVox Clips drawer, shown while the Clips button is not on the keyboard toolbar. It opens the Toolbar screen to put the Clips button there. Clips is a KeyVox brand name and stays in English.")
    }

    static var clipSavedTitle: String {
        String(localized: "Clip saved", comment: "Title of the small card shown on the KeyVox Scratch page after the person's first clip was saved. A clip is one saved piece of text in KeyVox Clips; clip stays in English.")
    }

    static var clipSavedSetupMessage: String {
        String(localized: "Add Clips to your keyboard toolbar to insert this clip in other apps.", comment: "Message on the Clip saved card on the KeyVox Scratch page while the Clips button is not on the keyboard toolbar. The first Clips is the name of the keyboard toolbar button; clip is one saved piece of text. Clip and Clips are KeyVox brand names and stay in English.")
    }

    static var clipSavedKeyboardMessage: String {
        String(localized: "Tap Clips on your keyboard, then tap this clip to insert it.", comment: "Message on the Clip saved card on the KeyVox Scratch page while the Clips button is already on the keyboard toolbar. Clips is the name of the keyboard toolbar button; clip is one saved piece of text. Clip and Clips are KeyVox brand names and stay in English.")
    }

    static var star: String {
        String(localized: "Star", comment: "VoiceOver label for the button in the KeyVox Clips drawer that stars a clip, which puts it with the starred clips at the top.")
    }

    static var unstar: String {
        String(localized: "Unstar", comment: "VoiceOver label for the button in the KeyVox Clips drawer that removes the star from a starred clip.")
    }

    static var clipText: String {
        String(localized: "Clip Text", comment: "VoiceOver name of the text editor in the KeyVox Clips clip editor. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var deleteClip: String {
        String(localized: "Delete Clip", comment: "VoiceOver label for the toolbar button in the KeyVox Clips clip editor that deletes the clip. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var save: String {
        String(localized: "Save", comment: "Button that saves: the changes to an entry in the Dictionary word sheet, and a new clip in the KeyVox Clips new clip sheet.")
    }

    static var deleteTitle: String {
        String(localized: "Delete Clip?", comment: "Title of the confirmation shown before deleting a clip from KeyVox Clips. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var deleteMessage: String {
        String(localized: "This will delete the clip and its text.", comment: "Message in the confirmation shown before deleting a clip from KeyVox Clips. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var shape: String {
        String(localized: "Shape", comment: "VoiceOver label for the row of shapes in the KeyVox Clips clip editor that picks the clip's shape.")
    }

    static var color: String {
        String(localized: "Color", comment: "VoiceOver label for the row of colors in the KeyVox Clips clip editor that picks the clip's color.")
    }
}
