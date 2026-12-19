import Foundation

/// The wording of the Scratch and Clips introduction. Its Scratch and Clips row headings are the
/// features' own names (`ClipsCopy.scratch`, the Clips toolbar button's name), and its setup
/// action is the Clips drawer's (`ClipsCopy.addClipsToKeyboard`).
enum ScratchClipsIntroCopy {
    static var title: String {
        String(localized: "Meet KeyVox Scratch and Clips", comment: "Title of the one-page introduction to KeyVox Scratch and Clips. KeyVox Scratch and Clips are brand names and stay in English.")
    }

    static var tagline: String {
        String(localized: "Write it once. Insert it from your keyboard.", comment: "Tagline under the title of the Scratch and Clips introduction.")
    }

    static var scratchRow: String {
        String(localized: "Open Scratch to write or dictate anything. It saves as you type.", comment: "Row under the Scratch heading in the Scratch and Clips introduction. Scratch is a brand name and stays in English.")
    }

    /// The Clips row, naming Scratch's Add button as `add`: its symbol on screen, its name to
    /// VoiceOver.
    static func clipsRow(add: String) -> String {
        String(localized: "Tap \(add) in Scratch to save a page as a clip you can reuse.", comment: "Row under the Clips heading in the Scratch and Clips introduction. The placeholder is Scratch's Add button: the plus symbol on screen, and the button's name for VoiceOver. Scratch is a brand name and stays in English; a clip is one saved piece of text in KeyVox Clips.")
    }

    static var keyboardHeading: String {
        String(localized: "On your keyboard", comment: "Heading of the third row in the Scratch and Clips introduction, shown like the Scratch and Clips headings above it.")
    }

    static var keyboardRow: String {
        String(localized: "The Clips button opens your clips and Scratch. Tap one to insert its text.", comment: "Row under the On your keyboard heading in the Scratch and Clips introduction. The Clips button is a keyboard toolbar button. Scratch, Clip, and Clips are KeyVox brand names and stay in English.")
    }

    static var devicesHeading: String {
        String(localized: "On all your devices", comment: "Heading of the fourth row in the Scratch and Clips introduction, shown like the Scratch and Clips headings above it.")
    }

    static var devicesRow: String {
        String(localized: "Scratch and your clips stay in sync with iCloud.", comment: "Row under the On all your devices heading in the Scratch and Clips introduction. A clip is one saved piece of text in KeyVox Clips. Scratch is a KeyVox brand name and stays in English; use Apple's official name for iCloud in this language.")
    }

    static var openScratch: String {
        String(localized: "Open Scratch", comment: "Main button of the Scratch and Clips introduction, which opens the KeyVox Scratch page. Scratch is a brand name and stays in English.")
    }
}
