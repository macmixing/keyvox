import Combine
import Foundation

@MainActor
final class KeyVoxSpeakIntroController: ObservableObject {
    @Published var isPresented: Bool
    @Published var introPresentation: KeyVoxSpeakSheetView.IntroPresentation

    private let defaults: UserDefaults
    private let forcePresentation: Bool
    private let forceFasterPresentation: Bool
    private let forceReinviteNeverUsedPresentation: Bool
    private let forceReinviteUsedBeforePresentation: Bool
    private let isSharedModelInstalled: () -> Bool
    private let firstLaunchAt: () -> Date?
    private let now: () -> Date
    private let isSpeakWaitingForCheckmark: () -> Bool
    private let presentationDelayNanoseconds: UInt64
    private var pendingPresentationTask: Task<Void, Never>?
    /// Set when iOS asks to paste during a Speak read; the paste page waits until KeyVox has
    /// left the foreground, so it shows the next time KeyVox opens.
    private var isPasteSetupDueAfterLeaving = false

    init(
        defaults: UserDefaults,
        forcePresentation: Bool = false,
        forceFasterPresentation: Bool = false,
        forceReinviteNeverUsedPresentation: Bool = false,
        forceReinviteUsedBeforePresentation: Bool = false,
        isSharedModelInstalled: @escaping () -> Bool = { false },
        firstLaunchAt: @escaping () -> Date? = { nil },
        now: @escaping () -> Date = Date.init,
        isSpeakWaitingForCheckmark: @escaping () -> Bool = { false },
        presentationDelayNanoseconds: UInt64 = 1_500_000_000
    ) {
        self.defaults = defaults
        self.forcePresentation = forcePresentation
        self.forceFasterPresentation = forceFasterPresentation
        self.forceReinviteNeverUsedPresentation = forceReinviteNeverUsedPresentation
        self.forceReinviteUsedBeforePresentation = forceReinviteUsedBeforePresentation
        self.isSharedModelInstalled = isSharedModelInstalled
        self.firstLaunchAt = firstLaunchAt
        self.now = now
        self.isSpeakWaitingForCheckmark = isSpeakWaitingForCheckmark
        self.presentationDelayNanoseconds = presentationDelayNanoseconds
        self.isPresented = false
        self.introPresentation = .full
    }

    func markDeferredUntilNextEligibleLaunch() {
        guard hasSeenIntro == false else { return }
        guard hasUsedKeyVoxSpeak == false else { return }
        defaults.set(true, forKey: UserDefaultsKeys.App.shouldShowKeyVoxSpeakIntroOnNextEligibleLaunch)
    }

    func handleAppDidBecomeActive(
        onboardingStore: OnboardingStore,
        isShowingReturnToHost: Bool
    ) {
        if let forcedIntroPresentation {
            presentForcedIntroIfNeeded(forcedIntroPresentation)
            return
        }

        if isPasteSetupDue {
            schedulePasteSetupPresentation(
                isShowingOnboarding: onboardingStore.shouldShowOnboarding,
                isShowingReturnToHost: isShowingReturnToHost
            )
            return
        }

        guard shouldShowOnNextEligibleLaunch else { return }
        guard isShowingReturnToHost == false else { return }
        guard onboardingStore.shouldShowOnboarding == false else { return }
        guard onboardingStore.hasCompletedOnboardingThisLaunch == false else { return }
        guard hasSeenIntro == false else { return }
        guard hasUsedKeyVoxSpeak == false else { return }
        guard pendingPresentationTask == nil else { return }

        pendingPresentationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: self.presentationDelayNanoseconds)
            guard Task.isCancelled == false else { return }
            guard shouldShowOnNextEligibleLaunch else { return }
            guard hasSeenIntro == false else { return }
            guard hasUsedKeyVoxSpeak == false else { return }

            defaults.set(false, forKey: UserDefaultsKeys.App.shouldShowKeyVoxSpeakIntroOnNextEligibleLaunch)
            introPresentation = .full
            isPresented = true
            pendingPresentationTask = nil
        }
    }

    /// iOS asked to paste during a Speak read, so KeyVox's page in Settings now shows Paste
    /// from Other Apps. The paste page shows on its own once.
    func markPasteSetupDue() {
        guard hasSeenPasteSetup == false else { return }
        isPasteSetupDueAfterLeaving = true
    }

    func handleAppDidEnterBackground() {
        guard isPasteSetupDueAfterLeaving else { return }
        isPasteSetupDueAfterLeaving = false
        defaults.set(true, forKey: UserDefaultsKeys.App.isKeyVoxSpeakPasteSetupDue)
    }

    /// Returns a function that waits for the scheduled presentation task to finish.
    @discardableResult
    func schedulePasteSetupPresentation(
        isShowingOnboarding: Bool,
        isShowingReturnToHost: Bool
    ) -> (@Sendable () async -> Void)? {
        guard isPasteSetupDue else { return nil }
        guard isShowingReturnToHost == false else { return nil }
        guard isShowingOnboarding == false else { return nil }
        guard isPresented == false else { return nil }
        guard pendingPresentationTask == nil else { return nil }

        let presentationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: self.presentationDelayNanoseconds)
            // The paste page sends people to Settings, so it waits for Speak's check mark.
            while Task.isCancelled == false, isSpeakWaitingForCheckmark() {
                try? await Task.sleep(nanoseconds: self.presentationDelayNanoseconds)
                await Task.yield()
            }
            guard Task.isCancelled == false else { return }
            guard isPasteSetupDue, isPresented == false else { return }

            introPresentation = .pasteSetup
            isPresented = true
            pendingPresentationTask = nil
        }
        pendingPresentationTask = presentationTask
        return { await presentationTask.value }
    }

    /// Returns a function that waits for the scheduled presentation task to finish.
    @discardableResult
    func schedulePresentationIfEligible() -> (@Sendable () async -> Void)? {
        if let forcedIntroPresentation {
            presentForcedIntroIfNeeded(forcedIntroPresentation)
            return nil
        }

        guard automaticPresentation != nil else { return nil }
        guard isPresented == false else { return nil }
        guard pendingPresentationTask == nil else { return nil }

        let presentationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: self.presentationDelayNanoseconds)
            guard Task.isCancelled == false else { return }
            guard let automaticPresentation else { return }

            introPresentation = automaticPresentation
            isPresented = true
            pendingPresentationTask = nil
        }
        pendingPresentationTask = presentationTask
        return { await presentationTask.value }
    }

    func present(
        introPresentation: KeyVoxSpeakSheetView.IntroPresentation
    ) {
        cancelPendingPresentation()
        self.introPresentation = introPresentation
        isPresented = true
    }

    func presentHelp(hasInstalledSpeakAssets: Bool) {
        present(
            introPresentation: KeyVoxSpeakFlowRules.helpPresentation(
                hasInstalledSpeakAssets: hasInstalledSpeakAssets,
                hasUsedKeyVoxSpeak: hasUsedKeyVoxSpeak,
                showsPastePage: hasBeenAskedToPaste
            )
        )
    }

    func cancelPendingPresentation() {
        pendingPresentationTask?.cancel()
        pendingPresentationTask = nil
    }

    func markFeatureUsed() {
        cancelPendingPresentation()
        defaults.set(true, forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak)
        defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
        guard isPresented, staysOpenWhenSpeakStarts == false else { return }
        markPresentedSheetSeen()
        isPresented = false
    }

    func dismiss() {
        cancelPendingPresentation()
        defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
        markPresentedSheetSeen()
        isPresented = false
    }

    var isAutomaticPresentationEligible: Bool {
        shouldShowOnNextEligibleLaunch == false
            && hasSeenIntro == false
            && hasUsedKeyVoxSpeak == false
    }

    var wantsPresentationOnEligibleLaunch: Bool {
        let wantsFullIntro = (shouldShowOnNextEligibleLaunch || isAutomaticPresentationEligible)
            && hasSeenIntro == false
            && hasUsedKeyVoxSpeak == false
        return wantsFullIntro || isFasterIntroEligible || isReinviteEligible
    }

    /// Settles who the one-time faster sheet and re-invite are for, as the app launches, so
    /// the answer comes from what someone had before this version and never from what they
    /// set up after it, a new install included.
    func settleOneTimeSheetAudiences() {
        settleFasterIntroAudienceIfNeeded()
        settleReinviteAudienceIfNeeded()
    }

    /// People who already set up Speak see what changed once; anyone who has not been
    /// through the Speak intro yet gets the full intro instead.
    var isFasterIntroEligible: Bool {
        settleFasterIntroAudienceIfNeeded()
        return hasSeenFasterIntro == false
            && (hasSeenIntro || hasUsedKeyVoxSpeak)
            && isSharedModelInstalled()
    }

    /// Settled once, at the first launch of this version: only people who already had Speak
    /// set up, with its engine installed, are told it got faster. Anyone else, a new install
    /// included, never gets that sheet, even after setting Speak up later.
    private func settleFasterIntroAudienceIfNeeded() {
        guard defaults.object(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro) == nil else { return }
        let hadSpeakSetUp = (hasSeenIntro || hasUsedKeyVoxSpeak) && isSharedModelInstalled()
        defaults.set(hadSpeakSetUp == false, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro)
    }

    /// People who went through the Speak intro and still do not have Speak set up are asked
    /// once more, if they had KeyVox long enough when this version first opened.
    var isReinviteEligible: Bool {
        settleReinviteAudienceIfNeeded()
        return hasSeenReinvite == false && isSharedModelInstalled() == false
    }

    /// Settled once, at the first launch of this version, by `KeyVoxSpeakReinvitePolicy`.
    /// Anyone outside it then, a new install included, never gets the re-invite.
    private func settleReinviteAudienceIfNeeded() {
        guard defaults.object(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakReinvite) == nil else { return }
        let isInAudience = KeyVoxSpeakReinvitePolicy.isInAudience(
            hasSeenIntro: hasSeenIntro,
            isSharedModelInstalled: isSharedModelInstalled(),
            firstLaunchAt: firstLaunchAt(),
            now: now()
        )
        defaults.set(isInAudience == false, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakReinvite)
    }

    /// The sheet a development launch flag asks for on every launch: the new-user intro, the
    /// sheet for people who already had Speak, or either re-invite. The first of those wins
    /// when several are set.
    private var forcedIntroPresentation: KeyVoxSpeakSheetView.IntroPresentation? {
        if forcePresentation {
            return .full
        }

        if forceFasterPresentation {
            return .fasterIntroduction
        }

        if forceReinviteNeverUsedPresentation {
            return .reinvite(hasUsedKeyVoxSpeak: false)
        }

        if forceReinviteUsedBeforePresentation {
            return .reinvite(hasUsedKeyVoxSpeak: true)
        }

        return nil
    }

    /// A sheet already open, such as one the user left for Settings, keeps its own pages.
    private func presentForcedIntroIfNeeded(_ forcedIntroPresentation: KeyVoxSpeakSheetView.IntroPresentation) {
        guard isPresented == false else { return }
        introPresentation = forcedIntroPresentation
        isPresented = true
    }

    private var automaticPresentation: KeyVoxSpeakSheetView.IntroPresentation? {
        if isAutomaticPresentationEligible {
            return .full
        }

        if isFasterIntroEligible {
            return .fasterIntroduction
        }

        if isReinviteEligible {
            return .reinvite(hasUsedKeyVoxSpeak: hasUsedKeyVoxSpeak)
        }

        return nil
    }

    /// A sheet with the try-it page asks people to start Speak from the shortcut while it is
    /// open, so Speak starting must not close it. The paste page on its own shows once, so
    /// Speak starting must not close it before it has been read either.
    private var staysOpenWhenSpeakStarts: Bool {
        let displayedScenes = introPresentation.displayedScenes
        return displayedScenes.contains(.speakAnywhere(.tryIt))
            || displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.pasteSetup.displayedScenes
    }

    /// The faster sheet and the re-invite teach the Speak Anywhere steps, so anyone who has been
    /// through a presentation with them never needs either afterwards. The paste page on its
    /// own shows once.
    private func markPresentedSheetSeen() {
        let displayedScenes = introPresentation.displayedScenes
        let showsSpeakAnywhereSteps = displayedScenes.contains { scene in
            if case .speakAnywhere = scene { return true }
            return false
        }
        if showsSpeakAnywhereSteps {
            defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro)
            defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakReinvite)
        }

        if displayedScenes == KeyVoxSpeakSheetView.IntroPresentation.pasteSetup.displayedScenes {
            defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakPasteSetup)
            defaults.set(false, forKey: UserDefaultsKeys.App.isKeyVoxSpeakPasteSetupDue)
        }
    }

    private var hasSeenIntro: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakIntro)
    }

    private var hasSeenFasterIntro: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakFasterIntro)
    }

    private var hasSeenReinvite: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakReinvite)
    }

    /// Whether the paste page is waiting to show on its own.
    var isPasteSetupDue: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.isKeyVoxSpeakPasteSetupDue) && hasSeenPasteSetup == false
    }

    private var hasSeenPasteSetup: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxSpeakPasteSetup)
    }

    /// iOS has asked to paste during a Speak read: the paste sheet is waiting for KeyVox to
    /// leave, is due, or has been seen.
    private var hasBeenAskedToPaste: Bool {
        isPasteSetupDueAfterLeaving
            || defaults.bool(forKey: UserDefaultsKeys.App.isKeyVoxSpeakPasteSetupDue)
            || hasSeenPasteSetup
    }

    private var hasUsedKeyVoxSpeak: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.hasUsedKeyVoxSpeak)
    }

    private var shouldShowOnNextEligibleLaunch: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.shouldShowKeyVoxSpeakIntroOnNextEligibleLaunch)
    }
}
