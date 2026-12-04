import Foundation

enum DictationShortcutSetupPage: Int, CaseIterable, Hashable {
    case shortcutIntro = 1
    case addShortcut
    case actionButtonIntro
    case actionButtonSettings
    case actionButtonShortcutOption
    case actionButtonShortcutSelection
    case actionButtonDemoPaste
    case actionButtonDemoHandoff

    /// The pages shown on a device. A device without an Action Button skips those pages, and its
    /// setup ends once the shortcut is added.
    static func available(hasActionButton: Bool) -> [Self] {
        hasActionButton ? allCases : allCases.filter { $0.isActionButtonPage == false }
    }

    /// The last page shown on a device.
    static func finalPage(hasActionButton: Bool) -> Self {
        let pages = available(hasActionButton: hasActionButton)
        return pages[pages.count - 1]
    }

    /// Whether this page teaches the Action Button.
    var isActionButtonPage: Bool {
        switch self {
        case .shortcutIntro, .addShortcut:
            false
        case .actionButtonIntro, .actionButtonSettings, .actionButtonShortcutOption,
             .actionButtonShortcutSelection, .actionButtonDemoPaste, .actionButtonDemoHandoff:
            true
        }
    }

    /// Where this page sits among the pages shown on a device.
    func availableIndex(hasActionButton: Bool) -> Int {
        Self.available(hasActionButton: hasActionButton).firstIndex(of: self) ?? 0
    }

    func next(hasActionButton: Bool) -> Self? {
        let pages = Self.available(hasActionButton: hasActionButton)
        let index = availableIndex(hasActionButton: hasActionButton) + 1
        return index < pages.count ? pages[index] : nil
    }

    func previous(hasActionButton: Bool) -> Self? {
        let pages = Self.available(hasActionButton: hasActionButton)
        let index = availableIndex(hasActionButton: hasActionButton) - 1
        return index >= 0 ? pages[index] : nil
    }

    /// This page when a device shows it, otherwise the device's last page. The hidden Action
    /// Button pages all come after the last page, so a guide left on one when the system reports
    /// a hinge lands where that device's setup ends.
    func shownPage(hasActionButton: Bool) -> Self {
        Self.available(hasActionButton: hasActionButton).contains(self)
            ? self
            : Self.finalPage(hasActionButton: hasActionButton)
    }

    var videoAccessibilityLabel: String? {
        switch self {
        case .shortcutIntro:
            nil
        case .addShortcut:
            String(localized: "Tap the button below to add the KeyVox shortcut.", comment: "VoiceOver label for the dictation shortcut setup video on the Add Shortcut page. KeyVox is a brand name and stays in English.")
        case .actionButtonIntro:
            String(localized: "Dictate with the Action Button.", comment: "VoiceOver label for the dictation shortcut setup video introducing the Action Button. Use Apple's official name for the Action Button in this language.")
        case .actionButtonSettings:
            String(localized: "Open iPhone Settings and tap “Action Button.”", comment: "VoiceOver label for the dictation shortcut setup video showing the Action Button page in Settings. Use Apple's official names for Settings and Action Button in this language.")
        case .actionButtonShortcutOption:
            String(localized: "Swipe through the options and find “Shortcut,” then tap “Choose a Shortcut…”", comment: "VoiceOver label for the dictation shortcut setup video showing the Action Button options. Use Apple's official names for the Shortcut option and the Choose a Shortcut… button in this language.")
        case .actionButtonShortcutSelection:
            String(localized: "Tap “Toggle KeyVox Dictation.”", comment: "VoiceOver label for the dictation shortcut setup video showing the shortcut list. “Toggle KeyVox Dictation” is the name of the bundled KeyVox shortcut and stays as written.")
        case .actionButtonDemoPaste:
            String(localized: "Press the Action Button to toggle KeyVox dictation. Press it again to transcribe your words. Paste your text into any app.", comment: "VoiceOver label for the dictation shortcut setup video demonstrating dictation with the Action Button. KeyVox is a brand name and stays in English; use Apple's official name for the Action Button in this language.")
        case .actionButtonDemoHandoff:
            String(localized: "Or start by pressing the Action Button and talking. Pull up the KeyVox keyboard and tap the dictation button. Turn your speech into text.", comment: "VoiceOver label for the dictation shortcut setup video demonstrating starting dictation with the Action Button and finishing it on the keyboard. KeyVox is a brand name and stays in English; use Apple's official name for the Action Button in this language.")
        }
    }

    var videoAsset: DictationShortcutSetupVideoAsset? {
        switch self {
        case .shortcutIntro:
            DictationShortcutSetupVideoAsset(
                name: "ShortcutHero",
                pixelWidth: 600,
                pixelHeight: 600
            )
        case .addShortcut:
            DictationShortcutSetupVideoAsset(
                name: "AddShortcutPage",
                pixelWidth: 1170,
                pixelHeight: 2100
            )
        case .actionButtonIntro:
            DictationShortcutSetupVideoAsset(
                name: "ActionButtonIntro",
                pixelWidth: 2150,
                pixelHeight: 2450,
                viewportPixelWidth: 1170
            )
        case .actionButtonSettings:
            DictationShortcutSetupVideoAsset(
                name: "ActionButtonSettings",
                pixelWidth: 1170,
                pixelHeight: 1850
            )
        case .actionButtonShortcutOption:
            DictationShortcutSetupVideoAsset(
                name: "ActionButtonShortcutOption",
                pixelWidth: 1170,
                pixelHeight: 2450
            )
        case .actionButtonShortcutSelection:
            DictationShortcutSetupVideoAsset(
                name: "ActionButtonShortcutSelection",
                pixelWidth: 1170,
                pixelHeight: 2450
            )
        case .actionButtonDemoPaste:
            DictationShortcutSetupVideoAsset(
                name: "ActionButtonDemoPaste",
                pixelWidth: 2150,
                pixelHeight: 2450,
                viewportPixelWidth: 1170
            )
        case .actionButtonDemoHandoff:
            DictationShortcutSetupVideoAsset(
                name: "ActionButtonDemoHandoff",
                pixelWidth: 2150,
                pixelHeight: 2450,
                viewportPixelWidth: 1170
            )
        }
    }

    /// The intro page's video on an iPhone with a hinge: the glowing shortcut alone, with no
    /// phone or arrow pointing at an Action Button it does not have.
    static let shortcutIntroHingeVideoAsset = DictationShortcutSetupVideoAsset(
        name: "ShortcutHeroGlow",
        pixelWidth: 600,
        pixelHeight: 600
    )
}
