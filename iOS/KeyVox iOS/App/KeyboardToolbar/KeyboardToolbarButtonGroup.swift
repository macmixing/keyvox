import Foundation

/// The groups the button gallery sorts the toolbar's buttons into, in the order it shows them.
enum KeyboardToolbarButtonGroup: CaseIterable, Hashable {
    case dictation
    case speak
    case keyVox

    var name: String {
        switch self {
        case .dictation:
            return String(localized: "Dictation", comment: "Name of a group of keyboard toolbar buttons in the Add a Button gallery: the buttons that change how dictation is written.")
        case .speak:
            return String(localized: "Speak", comment: "Name of a group of keyboard toolbar buttons in the Add a Button gallery, and of the toolbar button that reads copied text aloud. Speak is a KeyVox feature name and stays in English.")
        case .keyVox:
            return String(localized: "KeyVox", comment: "Name of a group of keyboard toolbar buttons in the Add a Button gallery: the buttons that open parts of the KeyVox app. KeyVox is a brand name and stays in English.")
        }
    }

    /// The groups that hold at least one button, in display order.
    static var shown: [KeyboardToolbarButtonGroup] {
        allCases.filter { group in KeyboardToolbarButton.allCases.contains { $0.group == group } }
    }

    /// The group's buttons, in catalog order.
    var buttons: [KeyboardToolbarButton] {
        KeyboardToolbarButton.allCases.filter { $0.group == self }
    }
}
