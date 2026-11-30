import Combine
import Foundation
import KeyVoxCore

@MainActor
final class OnboardingStore: ObservableObject {
    @Published private(set) var hasResolvedPersistentState: Bool

    @Published private(set) var hasCompletedOnboarding: Bool {
        didSet {
            guard !isRestoringPersistentState else { return }
            defaults.set(hasCompletedOnboarding, forKey: UserDefaultsKeys.App.hasCompletedOnboarding)
        }
    }

    @Published private(set) var hasCompletedWelcomeScreen: Bool {
        didSet {
            guard !isRestoringPersistentState else { return }
            defaults.set(hasCompletedWelcomeScreen, forKey: UserDefaultsKeys.App.hasCompletedOnboardingWelcome)
        }
    }

    @Published private(set) var hasCompletedLanguageSelection: Bool {
        didSet {
            guard !isRestoringPersistentState else { return }
            defaults.set(
                hasCompletedLanguageSelection,
                forKey: UserDefaultsKeys.App.hasCompletedOnboardingLanguageSelection
            )
        }
    }

    @Published private(set) var onboardingDictationLanguage: DictationLanguage? {
        didSet {
            guard !isRestoringPersistentState else { return }
            if let onboardingDictationLanguage {
                defaults.set(
                    onboardingDictationLanguage.rawValue,
                    forKey: UserDefaultsKeys.App.onboardingDictationLanguage
                )
            } else {
                defaults.removeObject(forKey: UserDefaultsKeys.App.onboardingDictationLanguage)
            }
        }
    }

    @Published private(set) var isForceOnboardingLaunch: Bool
    @Published private(set) var isForceDictationShortcutSetupLaunch: Bool
    @Published private(set) var hasPendingKeyboardTour: Bool {
        didSet {
            guard !isRestoringPersistentState else { return }
            defaults.set(hasPendingKeyboardTour, forKey: UserDefaultsKeys.App.hasPendingKeyboardTour)
        }
    }
    @Published private(set) var hasPendingDictationShortcutSetup: Bool {
        didSet {
            guard !isRestoringPersistentState else { return }
            defaults.set(
                hasPendingDictationShortcutSetup,
                forKey: UserDefaultsKeys.App.hasPendingDictationShortcutSetup
            )
        }
    }
    @Published private(set) var hasPendingKeyboardLanguageSetup: Bool {
        didSet {
            guard !isRestoringPersistentState else { return }
            defaults.set(
                hasPendingKeyboardLanguageSetup,
                forKey: UserDefaultsKeys.App.hasPendingKeyboardLanguageSetup
            )
        }
    }
    @Published private(set) var hasPassedWelcomeScreenThisLaunch: Bool
    @Published private(set) var hasPassedLanguageSelectionThisLaunch: Bool
    @Published private(set) var isPendingKeyboardTourRouteArmed: Bool
    @Published private(set) var isIgnoringPersistedPendingKeyboardTourThisLaunch: Bool
    @Published private(set) var hasCompletedOnboardingThisLaunch: Bool

    var shouldShowOnboarding: Bool {
        !hasCompletedOnboarding
            || isForceOnboardingLaunch
            || isForceDictationShortcutSetupLaunch
            || hasPendingKeyboardTour
            || hasPendingDictationShortcutSetup
            || hasPendingKeyboardLanguageSetup
    }

    var shouldShowWelcomeScreen: Bool {
        !hasPassedWelcomeScreenThisLaunch && (isForceOnboardingLaunch || !hasCompletedWelcomeScreen)
    }

    var shouldShowKeyboardTourScreen: Bool {
        hasPendingKeyboardTour
            && isPendingKeyboardTourRouteArmed
            && !isIgnoringPersistedPendingKeyboardTourThisLaunch
            && shouldShowOnboarding
    }

    var shouldShowKeyboardSetupScreen: Bool {
        hasPendingKeyboardTour
            && !isPendingKeyboardTourRouteArmed
            && !isIgnoringPersistedPendingKeyboardTourThisLaunch
            && shouldShowOnboarding
    }

    var shouldShowLanguageSelectionScreen: Bool {
        !hasPassedLanguageSelectionThisLaunch
            && (isForceOnboardingLaunch || !hasCompletedLanguageSelection)
    }

    var shouldShowDictationShortcutSetupScreen: Bool {
        (isForceDictationShortcutSetupLaunch || hasPendingDictationShortcutSetup)
            && shouldShowOnboarding
    }

    var shouldShowKeyboardLanguageSetupScreen: Bool {
        hasPendingKeyboardLanguageSetup && shouldShowOnboarding
    }

    var shouldSuppressReturnToHostView: Bool {
        shouldShowOnboarding || hasCompletedOnboardingThisLaunch
    }

    private let defaults: UserDefaults
    private var isRestoringPersistentState = false

    init(
        defaults: UserDefaults,
        runtimeFlags: RuntimeFlags,
        isProtectedDataAvailable: Bool = true
    ) {
        self.defaults = defaults
        let persistedCompletion = defaults.object(
            forKey: UserDefaultsKeys.App.hasCompletedOnboarding
        ) as? Bool
        let persistedPendingKeyboardTour = defaults.object(forKey: UserDefaultsKeys.App.hasPendingKeyboardTour) as? Bool ?? false
        let persistedPendingDictationShortcutSetup = defaults.object(
            forKey: UserDefaultsKeys.App.hasPendingDictationShortcutSetup
        ) as? Bool ?? false
        let persistedPendingKeyboardLanguageSetup = defaults.object(
            forKey: UserDefaultsKeys.App.hasPendingKeyboardLanguageSetup
        ) as? Bool ?? false
        hasResolvedPersistentState = isProtectedDataAvailable || persistedCompletion != nil
        hasCompletedOnboarding = persistedCompletion ?? false
        hasCompletedWelcomeScreen = defaults.object(forKey: UserDefaultsKeys.App.hasCompletedOnboardingWelcome) as? Bool ?? false
        hasCompletedLanguageSelection = defaults.object(
            forKey: UserDefaultsKeys.App.hasCompletedOnboardingLanguageSelection
        ) as? Bool ?? false
        onboardingDictationLanguage = defaults
            .string(forKey: UserDefaultsKeys.App.onboardingDictationLanguage)
            .map(DictationLanguage.init(rawValue:))
        isForceOnboardingLaunch = runtimeFlags.forceOnboarding
        isForceDictationShortcutSetupLaunch = runtimeFlags.forceDictationShortcutSetup
        hasPendingKeyboardTour = persistedPendingKeyboardTour
        hasPendingDictationShortcutSetup = runtimeFlags.forceOnboarding
            ? false
            : persistedPendingDictationShortcutSetup
        hasPendingKeyboardLanguageSetup = runtimeFlags.forceOnboarding
            ? false
            : persistedPendingKeyboardLanguageSetup
        hasPassedWelcomeScreenThisLaunch = runtimeFlags.forceDictationShortcutSetup
        hasPassedLanguageSelectionThisLaunch = runtimeFlags.forceDictationShortcutSetup
        isPendingKeyboardTourRouteArmed = false
        isIgnoringPersistedPendingKeyboardTourThisLaunch = runtimeFlags.forceOnboarding
        hasCompletedOnboardingThisLaunch = false
    }

    func resolvePersistentStateIfPossible(isProtectedDataAvailable: Bool) {
        guard !hasResolvedPersistentState, isProtectedDataAvailable else { return }

        defaults.synchronize()
        let persistedCompletion = defaults.object(
            forKey: UserDefaultsKeys.App.hasCompletedOnboarding
        ) as? Bool
        let persistedPendingKeyboardTour = defaults.object(
            forKey: UserDefaultsKeys.App.hasPendingKeyboardTour
        ) as? Bool ?? false
        let persistedPendingDictationShortcutSetup = defaults.object(
            forKey: UserDefaultsKeys.App.hasPendingDictationShortcutSetup
        ) as? Bool ?? false
        let persistedPendingKeyboardLanguageSetup = defaults.object(
            forKey: UserDefaultsKeys.App.hasPendingKeyboardLanguageSetup
        ) as? Bool ?? false

        isRestoringPersistentState = true
        hasCompletedOnboarding = persistedCompletion ?? false
        hasCompletedWelcomeScreen = defaults.object(
            forKey: UserDefaultsKeys.App.hasCompletedOnboardingWelcome
        ) as? Bool ?? false
        hasCompletedLanguageSelection = defaults.object(
            forKey: UserDefaultsKeys.App.hasCompletedOnboardingLanguageSelection
        ) as? Bool ?? false
        onboardingDictationLanguage = defaults
            .string(forKey: UserDefaultsKeys.App.onboardingDictationLanguage)
            .map(DictationLanguage.init(rawValue:))
        hasPendingKeyboardTour = persistedPendingKeyboardTour
        hasPendingDictationShortcutSetup = isForceOnboardingLaunch
            ? false
            : persistedPendingDictationShortcutSetup
        hasPendingKeyboardLanguageSetup = isForceOnboardingLaunch
            ? false
            : persistedPendingKeyboardLanguageSetup
        isRestoringPersistentState = false
        hasResolvedPersistentState = true
    }

    func completeOnboarding() {
        clearPendingKeyboardTour()
        clearPendingDictationShortcutSetup()
        clearPendingKeyboardLanguageSetup()
        defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenDictationShortcutSetup)
        hasCompletedOnboarding = true
        isForceOnboardingLaunch = false
        isForceDictationShortcutSetupLaunch = false
        hasCompletedOnboardingThisLaunch = true
    }

    func recordPendingKeyboardTour() {
        hasPendingKeyboardTour = true
        isPendingKeyboardTourRouteArmed = false
        isIgnoringPersistedPendingKeyboardTourThisLaunch = false
    }

    func clearPendingKeyboardTour() {
        hasPendingKeyboardTour = false
        isPendingKeyboardTourRouteArmed = false
        isIgnoringPersistedPendingKeyboardTourThisLaunch = false
    }

    func clearPendingDictationShortcutSetup() {
        hasPendingDictationShortcutSetup = false
    }

    func clearPendingKeyboardLanguageSetup() {
        hasPendingKeyboardLanguageSetup = false
    }

    func beginDictationShortcutSetup() {
        clearPendingKeyboardTour()
        clearPendingKeyboardLanguageSetup()
        hasPendingDictationShortcutSetup = true
    }

    func returnToSetupFromDictationShortcutSetup() {
        clearPendingDictationShortcutSetup()
        isForceDictationShortcutSetupLaunch = false
    }

    func beginKeyboardLanguageSetup() {
        clearPendingKeyboardTour()
        clearPendingDictationShortcutSetup()
        isForceDictationShortcutSetupLaunch = false
        hasPendingKeyboardLanguageSetup = true
    }

    func continueToKeyboardSetup() {
        recordPendingKeyboardTour()
        clearPendingDictationShortcutSetup()
        clearPendingKeyboardLanguageSetup()
        isForceDictationShortcutSetupLaunch = false
    }

    func completeWelcomeScreen() {
        hasCompletedWelcomeScreen = true
        hasPassedWelcomeScreenThisLaunch = true
    }

    func completeLanguageSelection(language: DictationLanguage) {
        onboardingDictationLanguage = language
        hasCompletedLanguageSelection = true
        hasPassedLanguageSelectionThisLaunch = true
    }

    func returnToLanguageSelection() {
        hasCompletedLanguageSelection = false
        hasPassedLanguageSelectionThisLaunch = false
    }

    func completeKeyboardTour() {
        completeOnboarding()
    }

    func handleAppDidEnterBackground() {
        hasCompletedOnboardingThisLaunch = false
    }

    func armPendingKeyboardTourRouteIfNeeded(isKeyboardEnabledInSystemSettings: Bool) {
        guard hasPendingKeyboardTour, !isIgnoringPersistedPendingKeyboardTourThisLaunch else { return }

        guard isKeyboardEnabledInSystemSettings else { return }

        isPendingKeyboardTourRouteArmed = true
    }
}
