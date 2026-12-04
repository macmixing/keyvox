import Foundation

/// The Speak Anywhere shortcut steps, in the dictation shortcut guide's order. The Speak sheets
/// and the Speak settings cover show the same pages.
enum SpeakAnywhereSetupPage: Int, CaseIterable, Hashable {
    case shortcutIntro = 1
    case addShortcut
    case actionButtonIntro
    case actionButtonSettings
    case actionButtonShortcutOption
    case actionButtonShortcutSelection
    case tryIt

    /// The pages shown on a device. A device without an Action Button skips those pages and goes
    /// from adding the shortcut to trying it.
    static func pages(hasActionButton: Bool) -> [Self] {
        hasActionButton ? allCases : allCases.filter { $0.isActionButtonPage == false }
    }

    /// This page when a device shows it, otherwise the first page the device shows after it. The
    /// try-it page follows every Action Button page and shows everywhere, so a guide left on a
    /// hidden page when the system reports a hinge moves on to it.
    func shownPage(hasActionButton: Bool) -> Self {
        let pages = Self.pages(hasActionButton: hasActionButton)
        guard pages.contains(self) == false else { return self }
        return pages.first { $0.rawValue > rawValue } ?? pages[pages.count - 1]
    }

    /// Whether this page teaches the Action Button. Trying the shortcut works however it is
    /// started, so every device shows the try-it page.
    var isActionButtonPage: Bool {
        switch self {
        case .shortcutIntro, .addShortcut, .tryIt:
            false
        case .actionButtonIntro, .actionButtonSettings, .actionButtonShortcutOption,
             .actionButtonShortcutSelection:
            true
        }
    }

    /// The sentence drawn into the page's video, which is also its VoiceOver label and its
    /// translated caption. The intro page's video has no words, and the try-it page has no video.
    var videoAccessibilityLabel: String? {
        switch self {
        case .shortcutIntro:
            nil
        case .addShortcut:
            String(localized: "Tap the button below to add the KeyVox shortcut.", comment: "VoiceOver label for the Speak Anywhere shortcut setup video on the Add Shortcut page. KeyVox is a brand name and stays in English.")
        case .actionButtonIntro:
            String(localized: "Speak with the Action Button.", comment: "VoiceOver label and caption for the Speak Anywhere shortcut setup video introducing the Action Button, which starts KeyVox Speak reading copied text aloud. Use Apple's official name for the Action Button in this language.")
        case .actionButtonSettings:
            String(localized: "Open iPhone Settings and tap “Action Button.”", comment: "VoiceOver label for the Speak Anywhere shortcut setup video showing the Action Button page in Settings. Use Apple's official names for Settings and Action Button in this language.")
        case .actionButtonShortcutOption:
            String(localized: "Swipe through the options and find “Shortcut,” then tap “Choose a Shortcut…”", comment: "VoiceOver label for the Speak Anywhere shortcut setup video showing the Action Button options. Use Apple's official names for the Shortcut option and the Choose a Shortcut… button in this language.")
        case .actionButtonShortcutSelection:
            String(localized: "Tap “Speak Anywhere.”", comment: "VoiceOver label and caption for the Speak Anywhere shortcut setup video showing the shortcut list. “Speak Anywhere” is the name of the bundled KeyVox shortcut and stays in English.")
        case .tryIt:
            nil
        }
    }

    /// The page's video, with the real pixel size of its file. The intro, Settings and Shortcut
    /// option videos are the dictation shortcut guide's own files.
    var videoAsset: DictationShortcutSetupVideoAsset? {
        switch self {
        case .shortcutIntro:
            DictationShortcutSetupPage.shortcutIntro.videoAsset
        case .addShortcut:
            DictationShortcutSetupVideoAsset(
                name: "SpeakAnywhereAddShortcutPage",
                pixelWidth: 1170,
                pixelHeight: 2100
            )
        case .actionButtonIntro:
            DictationShortcutSetupVideoAsset(
                name: "SpeakAnywhereActionButtonIntro",
                pixelWidth: 2150,
                pixelHeight: 2450,
                viewportPixelWidth: 1170
            )
        case .actionButtonSettings:
            DictationShortcutSetupPage.actionButtonSettings.videoAsset
        case .actionButtonShortcutOption:
            DictationShortcutSetupPage.actionButtonShortcutOption.videoAsset
        case .actionButtonShortcutSelection:
            DictationShortcutSetupVideoAsset(
                name: "SpeakAnywhereActionButtonShortcutSelection",
                pixelWidth: 1170,
                pixelHeight: 2450
            )
        case .tryIt:
            nil
        }
    }
}
