import Foundation

/// The wording of the buttons and the alert the Speak Anywhere shortcut steps share between the
/// Speak sheets and the Speak settings cover.
enum SpeakAnywhereSetupCopy {
    static var addShortcut: String {
        String(localized: "Add Shortcut", comment: "Button in the Speak Anywhere shortcut setup that adds the Speak Anywhere shortcut to the Shortcuts app.")
    }

    static var openSettings: String {
        String(localized: "Open Settings", comment: "Button in the Speak Anywhere shortcut setup that opens the Settings app. Use Apple's official name for Settings in this language.")
    }

    static var continueToNextPage: String {
        String(localized: "Continue", comment: "Button that moves to the next page of the Speak Anywhere shortcut setup.")
    }

    static var next: String {
        String(localized: "Next", comment: "Button that moves to the next page of the Speak Anywhere shortcut setup.")
    }

    static var errorAlertTitle: String {
        String(localized: "Unable to Complete Action", comment: "Title of the alert shown when a Speak Anywhere shortcut setup action fails.")
    }

    static var errorAlertDismiss: String {
        String(localized: "OK", comment: "Button that dismisses the Speak Anywhere shortcut setup error alert.")
    }

    static func title(for action: SpeakAnywhereSetupFlowRules.GuidedAction) -> String {
        switch action {
        case .addShortcut:
            addShortcut
        case .openSettings:
            openSettings
        case .continueToNextPage:
            continueToNextPage
        case .next:
            next
        }
    }

    static func title(for action: SpeakAnywhereSetupFlowRules.ReferenceAction) -> String {
        switch action {
        case .addShortcut:
            addShortcut
        case .openSettings:
            openSettings
        }
    }
}
