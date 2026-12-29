import Foundation

nonisolated enum UserDefaultsKeys {
    static let triggerBinding = "KeyVox.TriggerBinding"
    static let autoParagraphsEnabled = "KeyVox.AutoParagraphsEnabled"
    static let listFormattingEnabled = "KeyVox.ListFormattingEnabled"
    static let capsLockEnabled = "KeyVox.CapsLockEnabled"
    static let keyboardHapticsEnabled = "KeyVox.KeyboardHapticsEnabled"
    static let keyboardTheme = "KeyVox.KeyboardTheme"
    static let compactKeysEnabled = "KeyVox.CompactKeysEnabled"
    static let compactKeysActive = "KeyVox.CompactKeysActive"
    /// Whether the keyboard may split on an open foldable's inner display.
    static let splitKeyboardEnabled = "KeyVox.SplitKeyboardEnabled"
    /// Whether the keyboard is split where it may split, as the user last spread or pinched its
    /// keys, written by the keyboard.
    static let splitKeyboardActive = "KeyVox.SplitKeyboardActive"
    /// Whether the split keyboard's number pad sits at the left edge. The toolbar's starting layout
    /// also reads it, once (`KeyboardToolbarLayout.starting(isLeftHanded:)`).
    static let leftHandedKeyboardLayoutEnabled = "KeyVox.LeftHandedKeyboardLayoutEnabled"
    /// Which buttons the keyboard's toolbar shows and where, as `KeyboardToolbarLayoutStorage`
    /// saves it.
    static let keyboardToolbarLayout = "KeyVox.KeyboardToolbarLayout"
    static let autoCapitalizationEnabled = "KeyVox.AutoCapitalizationEnabled"
    static let autoCorrectionEnabled = "KeyVox.AutoCorrectionEnabled"
    static let shiftCapsLockEnabled = "KeyVox.ShiftCapsLockEnabled"
    static let predictiveTextEnabled = "KeyVox.PredictiveTextEnabled"
    static let swipeTypingEnabled = "KeyVox.SwipeTypingEnabled"
    static let emojiKeyboardEnabled = "KeyVox.EmojiKeyboardEnabled"
    static let periodShortcutEnabled = "KeyVox.PeriodShortcutEnabled"
    static let opensOnNumberPage = "KeyVox.OpensOnNumberPage"
    /// The languages the keyboard types in, by identifier, in the order its space bar switches
    /// through them.
    static let keyboardTypingLanguages = "KeyVox.KeyboardTypingLanguages"
    /// The letter layout the user chose for each typing language, by language identifier.
    static let keyboardLetterLayouts = "KeyVox.KeyboardLetterLayouts"
    /// The typing language the keyboard last typed in, by identifier, written by the keyboard.
    static let keyboardActiveTypingLanguage = "KeyVox.KeyboardActiveTypingLanguage"
    /// How many times the user reset what the keyboard learned from their typing.
    static let keyboardTypingMemoryResetGeneration = "KeyVox.KeyboardTypingMemoryResetGeneration"
    /// How many times the user reset what the keyboard learned from their typing in one language,
    /// by language identifier; a reset of every language counts in
    /// `keyboardTypingMemoryResetGeneration` instead.
    static let keyboardTypingMemoryLanguageResetGenerations = "KeyVox.KeyboardTypingMemoryLanguageResetGenerations"
    /// The emoji the keyboard's Frequently Used section ranks, as the user used them.
    static let emojiFrequentlyUsed = "KeyVox.EmojiFrequentlyUsed"
    /// The skin tone the user last chose for each emoji on the keyboard's emoji page.
    static let emojiSkinTones = "KeyVox.EmojiSkinTones"
    static let preferBuiltInMicrophone = "KeyVox.PreferBuiltInMicrophone"
    static let liveActivitiesEnabled = "KeyVox.LiveActivitiesEnabled"
    static let sessionDisableTiming = "KeyVox.SessionDisableTiming"
    static let speakTimeoutTiming = "KeyVox.SpeakTimeoutTiming"
    static let ttsVoice = "KeyVox.TTSVoice"
    static let selectedVibe = "KeyVox.SelectedVibe"

    enum App {
        static let activeDictationProvider = "KeyVox.App.ActiveDictationProvider"
        static let whisperDictationLanguage = "KeyVox.App.WhisperDictationLanguage"
        static let cachedAppStoreReleaseURL = "KeyVox.App.CachedAppStoreReleaseURL"
        static let cachedAppStoreReleaseVersion = "KeyVox.App.CachedAppStoreReleaseVersion"
        static let cachedAppUpdateUrgency = "KeyVox.App.CachedAppUpdateUrgency"
        static let lastAppUpdateCheckTime = "KeyVox.App.LastAppUpdateCheckTime"
        static let isTTSTranscriptExpanded = "KeyVox.App.IsTTSTranscriptExpanded"
        /// The shared page look (text size, theme, font, line spacing) and whether the Speak
        /// reader's dock shows, which `PageLookStore` owns. The stored keys stay as they were when
        /// only the Speak reader existed.
        static let speakReaderTextSize = "KeyVox.App.SpeakReaderTextSize"
        static let speakReaderTheme = "KeyVox.App.SpeakReaderTheme"
        static let speakReaderFont = "KeyVox.App.SpeakReaderFont"
        static let speakReaderLineSpacing = "KeyVox.App.SpeakReaderLineSpacing"
        static let speakReaderDockVisibility = "KeyVox.App.SpeakReaderDockVisibility"
        static let isTTSUnlocked = "KeyVox.App.IsTTSUnlocked"
        static let ttsFreeSpeakUsageDayStart = "KeyVox.App.TTSFreeSpeakUsageDayStart"
        static let ttsFreeSpeakUsageCount = "KeyVox.App.TTSFreeSpeakUsageCount"
        static let weeklyWordStatsPayload = "KeyVox.App.WeeklyWordStatsPayload"
        static let weeklyWordStatsInstallationID = "KeyVox.App.WeeklyWordStatsInstallationID"
        static let hasCompletedOnboarding = "KeyVox.App.HasCompletedOnboarding"
        static let hasCompletedOnboardingWelcome = "KeyVox.App.HasCompletedOnboardingWelcome"
        static let hasCompletedOnboardingLanguageSelection = "KeyVox.App.HasCompletedOnboardingLanguageSelection"
        static let onboardingDictationLanguage = "KeyVox.App.OnboardingDictationLanguage"
        static let hasPendingKeyboardTour = "KeyVox.App.HasPendingKeyboardTour"
        static let hasPendingDictationShortcutSetup = "KeyVox.App.HasPendingDictationShortcutSetup"
        static let hasPendingKeyboardLanguageSetup = "KeyVox.App.HasPendingKeyboardLanguageSetup"
        static let hasSeenDictationShortcutSetup = "KeyVox.App.HasSeenDictationShortcutSetup"
        static let dismissedDictationModelUpdatePromptID = "KeyVox.App.DismissedDictationModelUpdatePromptID"
        /// Whether the user has ever removed a button from the keyboard's toolbar.
        static let hasRemovedKeyboardToolbarButton = "KeyVox.App.HasRemovedKeyboardToolbarButton"
        /// The keyboard toolbar buttons this device has shown as new (`KeyboardToolbarNewButtons`).
        static let shownNewKeyboardToolbarButtons = "KeyVox.App.ShownNewKeyboardToolbarButtons"
        static let hasSeenKeyVoxSpeakIntro = "KeyVox.App.HasSeenKeyVoxSpeakIntro"
        static let hasUsedKeyVoxSpeak = "KeyVox.App.HasUsedKeyVoxSpeak"
        static let shouldShowKeyVoxSpeakIntroOnNextEligibleLaunch = "KeyVox.App.ShouldShowKeyVoxSpeakIntroOnNextEligibleLaunch"
        static let hasSeenKeyVoxSpeakFasterIntro = "KeyVox.App.HasSeenKeyVoxSpeakFasterIntro"
        /// Whether the one-time Speak re-invite is done with, settled at the first launch of the
        /// version that adds it (`KeyVoxSpeakIntroController`).
        static let hasSeenKeyVoxSpeakReinvite = "KeyVox.App.HasSeenKeyVoxSpeakReinvite"
        /// Whether the paste page shows on its own the next time KeyVox opens, set once iOS has
        /// asked to paste during a Speak read (`KeyVoxSpeakIntroController`).
        static let isKeyVoxSpeakPasteSetupDue = "KeyVox.App.IsKeyVoxSpeakPasteSetupDue"
        static let hasSeenKeyVoxSpeakPasteSetup = "KeyVox.App.HasSeenKeyVoxSpeakPasteSetup"
        /// The clipboard's change count when KeyVox last left the foreground (`SpeakClipboardReader`).
        static let speakClipboardChangeCountWhenLeft = "KeyVox.App.SpeakClipboardChangeCountWhenLeft"
        /// The clipboard's change count when its contents last changed while KeyVox was away
        /// (`SpeakClipboardReader`).
        static let speakClipboardChangeCountCopiedInAnotherApp = "KeyVox.App.SpeakClipboardChangeCountCopiedInAnotherApp"
        static let hasSeenKeyVoxVibesIntro = "KeyVox.App.HasSeenKeyVoxVibesIntro"
        static let hasInteractedWithKeyVoxVibes = "KeyVox.App.HasInteractedWithKeyVoxVibes"
        static let hasSeenKeyVoxVibesUpdate = "KeyVox.App.HasSeenKeyVoxVibesUpdate"
        /// Written only by versions that sold Vibes. Read to tell who already knows Vibes and who bought it.
        static let isVibesUnlocked = "KeyVox.App.IsVibesUnlocked"
        static let vibesTrialStartedAt = "KeyVox.App.VibesTrialStartedAt.v2"
        static let shouldShowKeyVoxVibesIntroOnNextEligibleLaunch = "KeyVox.App.ShouldShowKeyVoxVibesIntroOnNextEligibleLaunch"
        /// Whether the Scratch and Clips introduction is done with: closed on purpose, or Scratch
        /// was opened (`ScratchClipsGuidanceStore`).
        static let hasCompletedScratchClipsDiscovery = "KeyVox.App.HasCompletedScratchClipsDiscovery"
        /// Whether Add on the Scratch page has saved the page as a clip on this device
        /// (`ScratchClipsGuidanceStore`).
        static let hasSavedScratchPageAsClip = "KeyVox.App.HasSavedScratchPageAsClip"
        /// Whether the clip saved card has shown on this device (`ScratchClipsGuidanceStore`).
        static let hasShownClipSavedCard = "KeyVox.App.HasShownClipSavedCard"
        /// Whether Close was tapped on a clip saved card that offered to put Clips on the keyboard
        /// toolbar (`ScratchClipsGuidanceStore`).
        static let hasClosedClipSavedSetupCard = "KeyVox.App.HasClosedClipSavedSetupCard"
        /// The order the keyboard had left for the person's own clips when a debug walk-through of
        /// Scratch and Clips began, kept until a launch without one (`ScratchClipsOnboardingPreview`).
        static let scratchClipsOnboardingPreviewHeldClipOrder = "KeyVox.App.ScratchClipsOnboardingPreviewHeldClipOrder"
        /// When KeyVox first opened on this device (`AppFirstLaunchStore`). The stored name
        /// comes from the review request, which recorded it first, so the dates it saved carry on.
        static let firstLaunchAt = "KeyVox.App.Review.FirstLaunchAt"
        static let reviewLastSuccessfulDictationAt = "KeyVox.App.Review.LastSuccessfulDictationAt"
        static let reviewLastRequestedVersion = "KeyVox.App.Review.LastRequestedVersion"
    }

    enum iCloud {
        static let dictionaryLastModifiedAt = "KeyVox.iCloud.DictionaryLastModifiedAt"
        static let triggerBindingLastModifiedAt = "KeyVox.iCloud.TriggerBindingLastModifiedAt"
        static let autoParagraphsLastModifiedAt = "KeyVox.iCloud.AutoParagraphsLastModifiedAt"
        static let listFormattingLastModifiedAt = "KeyVox.iCloud.ListFormattingLastModifiedAt"
        static let keyboardToolbarLayoutLastModifiedAt = "KeyVox.iCloud.KeyboardToolbarLayoutLastModifiedAt"
        static let speakReaderTextSizeLastModifiedAt = "KeyVox.iCloud.SpeakReaderTextSizeLastModifiedAt"
        static let speakReaderThemeLastModifiedAt = "KeyVox.iCloud.SpeakReaderThemeLastModifiedAt"
        static let speakReaderFontLastModifiedAt = "KeyVox.iCloud.SpeakReaderFontLastModifiedAt"
        static let speakReaderLineSpacingLastModifiedAt = "KeyVox.iCloud.SpeakReaderLineSpacingLastModifiedAt"
        static let speakReaderDockVisibilityLastModifiedAt = "KeyVox.iCloud.SpeakReaderDockVisibilityLastModifiedAt"
    }
}
