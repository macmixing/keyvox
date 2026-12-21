import Foundation

struct RuntimeFlags {
    static let forceOnboardingEnvironmentKey = "KEYVOX_FORCE_ONBOARDING"
    static let forceDictationShortcutSetupEnvironmentKey = "KEYVOX_FORCE_DICTATION_SHORTCUT_SETUP"
    static let bypassTTSFreeSpeakLimitEnvironmentKey = "KEYVOX_BYPASS_TTS_FREE_SPEAK_LIMIT"
    static let forceKeyVoxSpeakIntroEnvironmentKey = "KEYVOX_FORCE_KEYVOX_SPEAK_INTRO"
    static let forceKeyVoxSpeakFasterIntroEnvironmentKey = "KEYVOX_FORCE_KEYVOX_SPEAK_FASTER_INTRO"
    static let forceKeyVoxSpeakReinviteNeverUsedEnvironmentKey = "KEYVOX_FORCE_KEYVOX_SPEAK_REINVITE_NEVER_USED"
    static let forceKeyVoxSpeakReinviteUsedBeforeEnvironmentKey = "KEYVOX_FORCE_KEYVOX_SPEAK_REINVITE_USED_BEFORE"
    static let bypassVibesTrialEnvironmentKey = "KEYVOX_BYPASS_VIBES_TRIAL"
    static let vibesTrialDurationSecondsEnvironmentKey = "KEYVOX_VIBES_TRIAL_DURATION_SECONDS"
    static let resetVibesTrialEnvironmentKey = "KEYVOX_RESET_VIBES_TRIAL"
    static let forceKeyVoxVibesIntroEnvironmentKey = "KEYVOX_FORCE_KEYVOX_VIBES_INTRO"
    static let forceTTSRegenerationEnvironmentKey = "KEYVOX_FORCE_TTS_REGENERATION"
    static let useLocalPromotionManifestEnvironmentKey = "KEYVOX_USE_LOCAL_PROMOTION_MANIFEST"
    static let promotionPreviewCampaignIDEnvironmentKey = "KEYVOX_PROMOTION_PREVIEW_CAMPAIGN_ID"
    static let showUsedPromotionsEnvironmentKey = "KEYVOX_PROMOTION_SHOW_USED"
    static let resetUsedPromotionsEnvironmentKey = "KEYVOX_PROMOTION_RESET_USED"
    static let forceFreshDictionaryInstallEnvironmentKey = "KEYVOX_FORCE_FRESH_DICTIONARY_INSTALL"
    static let forceScratchClipsOnboardingEnvironmentKey = "KEYVOX_FORCE_SCRATCH_CLIPS_ONBOARDING"

    let forceOnboarding: Bool
    let forceDictationShortcutSetup: Bool
    let bypassTTSFreeSpeakLimit: Bool
    let forceKeyVoxSpeakIntro: Bool
    let forceKeyVoxSpeakFasterIntro: Bool
    let forceKeyVoxSpeakReinviteNeverUsed: Bool
    let forceKeyVoxSpeakReinviteUsedBefore: Bool
    let bypassVibesTrial: Bool
    let vibesTrialDurationOverride: TimeInterval?
    let resetVibesTrial: Bool
    let forceKeyVoxVibesIntro: Bool
    let forceTTSRegeneration: Bool
    let useLocalPromotionManifest: Bool
    let promotionPreviewCampaignID: String?
    /// Shows promotions whose button was used; debug builds only.
    let showUsedPromotions: Bool
    /// `all`, or promotion IDs separated by commas, whose used state is forgotten at launch; debug builds only.
    let resetUsedPromotions: String?
    let forceFreshDictionaryInstall: Bool
    /// Walks through Scratch and Clips as someone new to them; debug builds only.
    let forceScratchClipsOnboarding: Bool

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        forceOnboarding = Self.isEnabled(
            environmentValue: environment[Self.forceOnboardingEnvironmentKey]
        )
        forceDictationShortcutSetup = Self.isEnabled(
            environmentValue: environment[Self.forceDictationShortcutSetupEnvironmentKey]
        )
        bypassTTSFreeSpeakLimit = Self.isEnabled(
            environmentValue: environment[Self.bypassTTSFreeSpeakLimitEnvironmentKey]
        )
        forceKeyVoxSpeakIntro = Self.isEnabled(
            environmentValue: environment[Self.forceKeyVoxSpeakIntroEnvironmentKey]
        )
        forceKeyVoxSpeakFasterIntro = Self.isEnabled(
            environmentValue: environment[Self.forceKeyVoxSpeakFasterIntroEnvironmentKey]
        )
        forceKeyVoxSpeakReinviteNeverUsed = Self.isEnabled(
            environmentValue: environment[Self.forceKeyVoxSpeakReinviteNeverUsedEnvironmentKey]
        )
        forceKeyVoxSpeakReinviteUsedBefore = Self.isEnabled(
            environmentValue: environment[Self.forceKeyVoxSpeakReinviteUsedBeforeEnvironmentKey]
        )
        bypassVibesTrial = Self.isEnabled(
            environmentValue: environment[Self.bypassVibesTrialEnvironmentKey]
        )
        vibesTrialDurationOverride = Self.positiveTimeInterval(
            environmentValue: environment[Self.vibesTrialDurationSecondsEnvironmentKey]
        )
        resetVibesTrial = Self.isEnabled(
            environmentValue: environment[Self.resetVibesTrialEnvironmentKey]
        )
        forceKeyVoxVibesIntro = Self.isEnabled(
            environmentValue: environment[Self.forceKeyVoxVibesIntroEnvironmentKey]
        )
        forceTTSRegeneration = Self.isEnabled(
            environmentValue: environment[Self.forceTTSRegenerationEnvironmentKey]
        )
        #if DEBUG
        useLocalPromotionManifest = Self.isEnabled(
            environmentValue: environment[Self.useLocalPromotionManifestEnvironmentKey]
        )
        promotionPreviewCampaignID = Self.nonEmptyValue(
            environmentValue: environment[Self.promotionPreviewCampaignIDEnvironmentKey]
        )
        showUsedPromotions = Self.isEnabled(
            environmentValue: environment[Self.showUsedPromotionsEnvironmentKey]
        )
        resetUsedPromotions = Self.nonEmptyValue(
            environmentValue: environment[Self.resetUsedPromotionsEnvironmentKey]
        )
        #else
        useLocalPromotionManifest = false
        promotionPreviewCampaignID = nil
        showUsedPromotions = false
        resetUsedPromotions = nil
        #endif
        #if DEBUG
        forceFreshDictionaryInstall = Self.isEnabled(
            environmentValue: environment[Self.forceFreshDictionaryInstallEnvironmentKey]
        )
        forceScratchClipsOnboarding = Self.isEnabled(
            environmentValue: environment[Self.forceScratchClipsOnboardingEnvironmentKey]
        )
        #else
        forceFreshDictionaryInstall = false
        forceScratchClipsOnboarding = false
        #endif
    }

    private static func isEnabled(environmentValue: String?) -> Bool {
        let normalizedValue = environmentValue?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        return normalizedValue == "1"
            || normalizedValue == "true"
            || normalizedValue == "yes"
    }

    private static func positiveTimeInterval(environmentValue: String?) -> TimeInterval? {
        guard let environmentValue else { return nil }
        let trimmedValue = environmentValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let seconds = TimeInterval(trimmedValue), seconds > 0 else { return nil }

        #if DEBUG
        return seconds
        #else
        return nil
        #endif
    }

    private static func nonEmptyValue(environmentValue: String?) -> String? {
        guard let value = environmentValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              value.isEmpty == false else {
            return nil
        }
        return value
    }
}
