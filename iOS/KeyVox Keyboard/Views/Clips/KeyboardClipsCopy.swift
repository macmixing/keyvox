import Foundation

/// The wording inside the keyboard's Clips drawer.
enum KeyboardClipsCopy {
    static var scratch: String {
        String(localized: "Scratch", comment: "Name on the last tile of the keyboard's Clips drawer, which inserts the text of the user's KeyVox Scratch page. Scratch is a KeyVox feature name and stays in English.")
    }

    static var emptyDrawer: String {
        String(localized: "Scratch it. Clip it. Star it.", comment: "Shown in the keyboard's Clips drawer when no clip is starred yet: a short slogan for writing in KeyVox Scratch, saving the text as a clip, and starring it. Scratch is a brand name and stays in English.")
    }
}
