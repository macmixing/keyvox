import Foundation

/// What the KeyVox app shows for each toolbar button: its name, icon, description, gallery group,
/// and the extra words the gallery's search matches. The Toolbar screen's preview, its panel, and
/// the button gallery all read from here.
extension KeyboardToolbarButton {
    enum Icon: Equatable {
        case system(String)
        case asset(String)
    }

    /// The buttons the gallery offers, in catalog order: every one that can leave the toolbar.
    static var galleryButtons: [KeyboardToolbarButton] {
        allCases.filter { $0.isRequired == false }
    }

    var name: String {
        switch self {
        case .settings:
            return String(localized: "Settings", comment: "Name of the keyboard toolbar button that opens KeyVox settings, shown on the Toolbar screen.")
        case .speak:
            return String(localized: "Speak", comment: "Name of the keyboard toolbar button that reads copied text aloud, shown on the Toolbar screen and in the Add a Button gallery. Speak is a KeyVox feature name and stays in English.")
        case .dictionary:
            return String(localized: "Dictionary", comment: "Name of the keyboard toolbar button that opens the user's list of custom words, shown on the Toolbar screen and in the Add a Button gallery.")
        case .paragraphs:
            return String(localized: "Paragraphs", comment: "Name of the keyboard toolbar button that turns automatic paragraph breaks in dictation on or off, shown on the Toolbar screen and in the Add a Button gallery.")
        case .lists:
            return String(localized: "Lists", comment: "Name of the keyboard toolbar button that turns automatic lists in dictation on or off, shown on the Toolbar screen and in the Add a Button gallery.")
        case .capsLock:
            return String(localized: "Caps Lock", comment: "Name of the keyboard toolbar button that puts dictation in all capitals, shown on the Toolbar screen and in the Add a Button gallery. Use the term the system keyboard uses in this language.")
        case .vibes:
            return String(localized: "Vibes", comment: "Name of the keyboard toolbar button that shows and switches the rewrite style, shown on the Toolbar screen and in the Add a Button gallery. Vibes is a KeyVox feature name and stays in English.")
        case .microphone:
            return String(localized: "Microphone", comment: "Name of the keyboard toolbar button that starts and stops dictation, shown on the Toolbar screen.")
        case .autoCapitalization:
            return KeyboardSettingsCopy.autoCapitalizationTitle
        case .autoCorrection:
            return KeyboardSettingsCopy.autoCorrectionTitle
        case .clips:
            return String(localized: "Clips", comment: "Name of the keyboard toolbar button that opens the user's starred clips and Scratch on the keyboard, shown on the Toolbar screen and in the Add a Button gallery. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
        }
    }

    var icon: Icon {
        switch self {
        case .settings: return .system("gearshape.fill")
        case .speak: return .asset("speak-mark")
        case .dictionary: return .system("text.book.closed.fill")
        case .paragraphs: return .system("text.alignleft")
        case .lists: return .system("list.number")
        case .capsLock: return .system("capslock")
        case .vibes: return .asset("vibes-logo")
        case .microphone: return .asset("microphone-icon")
        case .autoCapitalization: return .system("textformat")
        case .autoCorrection: return .system("text.badge.checkmark")
        case .clips: return .asset("keyvox-clips-mark")
        }
    }

    var buttonDescription: String {
        switch self {
        case .settings:
            return String(localized: "Opens KeyVox settings. Turns into Cancel while you dictate or listen.", comment: "Description of the Settings keyboard toolbar button. While the user dictates or KeyVox reads text aloud, the same button becomes a Cancel button. KeyVox is a brand name and stays in English.")
        case .speak:
            return String(localized: "Reads text you copied out loud.", comment: "Description of the Speak keyboard toolbar button.")
        case .dictionary:
            return String(localized: "Opens your list of custom words.", comment: "Description of the Dictionary keyboard toolbar button.")
        case .paragraphs:
            return String(localized: "Adds paragraph breaks as you dictate. Press and hold to add them to your last untouched dictation.", comment: "Description of the Paragraphs keyboard toolbar button.")
        case .lists:
            return String(localized: "Turns spoken numbered lists into neat lists. Press and hold to insert or remove a list on your last untouched dictation.", comment: "Description of the Lists keyboard toolbar button.")
        case .capsLock:
            return String(localized: "Puts your dictation in all capitals. Press and hold to change the capitals in your last untouched dictation.", comment: "Description of the Caps Lock keyboard toolbar button.")
        case .vibes:
            return String(localized: "Shows your rewrite style. Tap to switch styles. Press and hold to restyle your last untouched dictation. Takes two spaces.", comment: "Description of the Vibes keyboard toolbar button. A space is one of the toolbar's equal positions; this button is two of them wide.")
        case .microphone:
            return String(localized: "Starts and stops dictation. While Speak reads aloud, pauses and resumes it.", comment: "Description of the Microphone keyboard toolbar button. Speak is a KeyVox feature name and stays in English.")
        case .autoCapitalization:
            return String(localized: "Capitalizes words for you as you type. Tap to turn it on or off.", comment: "Description of the Auto-Capitalization keyboard toolbar button.")
        case .autoCorrection:
            return String(localized: "Fixes misspelled words as you type. Tap to turn it on or off.", comment: "Description of the Auto-Correction keyboard toolbar button.")
        case .clips:
            return String(localized: "Opens your starred clips and Scratch in place of the keys. Tap one to insert its text. Press and hold the Clips button to insert the first one, even if it’s Scratch. Make or star clips in Scratch at the top of Home.", comment: "Description of the Clips keyboard toolbar button. A clip is one saved piece of text in KeyVox Clips, and a starred clip is one the user marked with a star. Home is the app's Home tab. Scratch, Clip, and Clips are KeyVox brand names and stay in English.")
        }
    }

    var group: KeyboardToolbarButtonGroup {
        switch self {
        case .settings, .speak, .dictionary, .clips: return .keyVox
        case .paragraphs, .lists, .capsLock, .vibes, .microphone: return .dictation
        case .autoCapitalization, .autoCorrection: return .typing
        }
    }

    /// Extra words the gallery's search matches besides the name and description, separated by
    /// spaces; none for the buttons that always stay, which the gallery never offers.
    var searchWords: String {
        switch self {
        case .settings, .microphone:
            return ""
        case .speak:
            return String(localized: "read aloud listen voice", comment: "Extra search words for the Speak keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button.")
        case .dictionary:
            return String(localized: "words names spelling", comment: "Extra search words for the Dictionary keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button.")
        case .paragraphs:
            return String(localized: "breaks spacing", comment: "Extra search words for the Paragraphs keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button.")
        case .lists:
            return String(localized: "bullets numbered steps", comment: "Extra search words for the Lists keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button.")
        case .capsLock:
            return String(localized: "capitals uppercase shout", comment: "Extra search words for the Caps Lock keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button.")
        case .vibes:
            return String(localized: "style rewrite tone casual", comment: "Extra search words for the Vibes keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button.")
        case .autoCapitalization:
            return String(localized: "shift uppercase sentences", comment: "Extra search words for the Auto-Capitalization keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button.")
        case .autoCorrection:
            return String(localized: "spelling typos autocorrect", comment: "Extra search words for the Auto-Correction keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button.")
        case .clips:
            return String(localized: "snippets saved text paste scratch starred", comment: "Extra search words for the Clips keyboard toolbar button in the Add a Button gallery, separated by spaces. Never shown; use words a user might type to find this button. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
        }
    }
}

extension KeyboardToolbarMicrophoneStyle {
    var name: String {
        switch self {
        case .largeCircle:
            return String(localized: "Large Circle", comment: "VoiceOver name of the two-space round microphone button style in the Button Style card on the Toolbar screen.")
        case .smallCircle:
            return String(localized: "Small Circle", comment: "VoiceOver name of the one-space round microphone button style in the Button Style card on the Toolbar screen.")
        case .square:
            return String(localized: "Square", comment: "VoiceOver name of the one-space square microphone button style in the Button Style card on the Toolbar screen.")
        }
    }
}
