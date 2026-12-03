import Foundation

/// What the button under each Speak Anywhere shortcut step does.
enum SpeakAnywhereSetupFlowRules {
    /// The button while a Speak sheet walks someone through the steps.
    enum GuidedAction: Equatable {
        case addShortcut
        case openSettings
        /// Moves on from a page that only introduces what comes next.
        case continueToNextPage
        case next
    }

    /// The button while the steps are browsed from Speak settings.
    enum ReferenceAction: Equatable {
        case addShortcut
        case openSettings
    }

    /// Add Shortcut and Open Settings each become Next once asked for, so coming back from the
    /// Shortcuts app or Settings does not open them again.
    static func guidedAction(
        for page: SpeakAnywhereSetupPage,
        hasRequestedShortcutInstallation: Bool,
        hasRequestedSettings: Bool
    ) -> GuidedAction {
        switch page {
        case .addShortcut:
            hasRequestedShortcutInstallation ? .next : .addShortcut
        case .shortcutIntro, .actionButtonIntro:
            .continueToNextPage
        case .actionButtonSettings, .actionButtonShortcutOption, .tryIt:
            .next
        case .actionButtonShortcutSelection:
            hasRequestedSettings ? .next : .openSettings
        }
    }

    /// Only the pages with something to do show a button there; the others are just read.
    static func referenceAction(for page: SpeakAnywhereSetupPage) -> ReferenceAction? {
        switch page {
        case .addShortcut:
            .addShortcut
        case .actionButtonShortcutSelection:
            .openSettings
        case .shortcutIntro, .actionButtonIntro, .actionButtonSettings, .actionButtonShortcutOption, .tryIt:
            nil
        }
    }
}
