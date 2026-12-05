import Foundation

/// The groups the button gallery sorts the toolbar's buttons into, in the order it shows them.
enum KeyboardToolbarButtonGroup: CaseIterable, Hashable {
    case dictation
    case keyVox
    case typing

    var name: String {
        switch self {
        case .dictation:
            return String(localized: "Dictation", comment: "Name of a group of keyboard toolbar buttons in the Add a Button gallery: the buttons that change how dictation is written.")
        case .keyVox:
            return String(localized: "KeyVox", comment: "Name of a group of keyboard toolbar buttons in the Add a Button gallery: the buttons for KeyVox's own features. KeyVox is a brand name and stays in English.")
        case .typing:
            return String(localized: "Typing", comment: "Name of a group of keyboard toolbar buttons in the Add a Button gallery: the buttons that change how the keyboard types.")
        }
    }

    /// The groups that hold at least one button the gallery offers, in display order.
    static var shown: [KeyboardToolbarButtonGroup] {
        allCases.filter { $0.buttons.isEmpty == false }
    }

    /// The group's buttons the gallery offers, in catalog order.
    var buttons: [KeyboardToolbarButton] {
        KeyboardToolbarButton.galleryButtons.filter { $0.group == self }
    }
}
