import Foundation

/// The wording inside the keyboard's Clips drawer.
enum KeyboardClipsCopy {
    static var scratch: String {
        String(localized: "Scratch", comment: "Name on the Scratch tile of the keyboard's Clips drawer, which inserts the text of the user's KeyVox Scratch page. Scratch is a KeyVox feature name and stays in English.")
    }

    static var emptyDrawer: String {
        String(localized: "Scratch it. Clip it. Use it.", comment: "Shown in the keyboard's Clips drawer when the chosen filter leaves only Scratch: a short slogan for writing in KeyVox Scratch, saving the text as a clip, and using it. Scratch, Clip, and Clips are KeyVox brand names and stay in English.")
    }

    static var noStarredClips: String {
        String(localized: "Make or star clips in Scratch, in the KeyVox app.", comment: "Shown in the keyboard's Clips drawer when no clip is starred: where to make clips and star them, the Scratch page of the KeyVox app. KeyVox and Scratch are brand names and stay in English; a clip is one saved piece of text in KeyVox Clips.")
    }
}
