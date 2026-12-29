import Combine
import Foundation

@MainActor
final class KeyVoxVibesIntroController: ObservableObject {
    @Published var isPresented: Bool
    @Published var introPresentation: KeyVoxVibesSheetView.IntroPresentation

    private let defaults: UserDefaults
    private let forcePresentation: Bool
    private let forceUpdatePresentation: Bool
    private let forcePurchasedUpdatePresentation: Bool
    private let isVibesAIInstalled: () -> Bool
    private let isSavedStateReadable: () -> Bool
    private let presentationDelayNanoseconds: UInt64
    private var pendingPresentationTask: Task<Void, Never>?

    init(
        defaults: UserDefaults,
        forcePresentation: Bool = false,
        forceUpdatePresentation: Bool = false,
        forcePurchasedUpdatePresentation: Bool = false,
        isVibesAIInstalled: @escaping () -> Bool = { false },
        isSavedStateReadable: @escaping () -> Bool = { true },
        presentationDelayNanoseconds: UInt64 = 1_500_000_000
    ) {
        self.defaults = defaults
        self.forcePresentation = forcePresentation
        self.forceUpdatePresentation = forceUpdatePresentation
        self.forcePurchasedUpdatePresentation = forcePurchasedUpdatePresentation
        self.isVibesAIInstalled = isVibesAIInstalled
        self.isSavedStateReadable = isSavedStateReadable
        self.presentationDelayNanoseconds = presentationDelayNanoseconds
        self.isPresented = false
        self.introPresentation = .full
    }

    func markDeferredUntilNextEligibleLaunch() {
        guard hasSeenIntro == false else { return }
        guard hasInteractedWithKeyVoxVibes == false else { return }
        defaults.set(true, forKey: UserDefaultsKeys.App.shouldShowKeyVoxVibesIntroOnNextEligibleLaunch)
    }

    func handleAppDidBecomeActive(
        onboardingStore: OnboardingStore,
        isShowingReturnToHost: Bool
    ) {
        if let forcedPresentation {
            presentForcedSheetIfNeeded(forcedPresentation)
            return
        }

        // `schedulePresentationIfEligible` shows the update sheet.
        guard isUpdateEligible == false else { return }
        guard shouldShowOnNextEligibleLaunch else { return }
        guard isShowingReturnToHost == false else { return }
        guard onboardingStore.shouldShowOnboarding == false else { return }
        guard onboardingStore.hasCompletedOnboardingThisLaunch == false else { return }
        guard hasSeenIntro == false else { return }
        guard hasInteractedWithKeyVoxVibes == false else { return }
        guard pendingPresentationTask == nil else { return }

        pendingPresentationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { pendingPresentationTask = nil }
            try? await Task.sleep(nanoseconds: self.presentationDelayNanoseconds)
            guard Task.isCancelled == false else { return }
            guard shouldShowOnNextEligibleLaunch else { return }
            guard hasSeenIntro == false else { return }
            guard hasInteractedWithKeyVoxVibes == false else { return }

            defaults.set(false, forKey: UserDefaultsKeys.App.shouldShowKeyVoxVibesIntroOnNextEligibleLaunch)
            introPresentation = .full
            isPresented = true
        }
    }

    /// Returns a function that waits for the scheduled presentation task to finish.
    @discardableResult
    func schedulePresentationIfEligible() -> (@Sendable () async -> Void)? {
        if let forcedPresentation {
            presentForcedSheetIfNeeded(forcedPresentation)
            return nil
        }

        guard automaticPresentation != nil else { return nil }
        guard isPresented == false else { return nil }
        guard pendingPresentationTask == nil else { return nil }

        let presentationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { pendingPresentationTask = nil }
            try? await Task.sleep(nanoseconds: self.presentationDelayNanoseconds)
            guard Task.isCancelled == false else { return }
            guard let automaticPresentation else { return }

            introPresentation = automaticPresentation
            isPresented = true
        }
        pendingPresentationTask = presentationTask
        return { await presentationTask.value }
    }

    func present(introPresentation: KeyVoxVibesSheetView.IntroPresentation) {
        cancelPendingPresentation()
        self.introPresentation = introPresentation
        isPresented = true
    }

    func cancelPendingPresentation() {
        pendingPresentationTask?.cancel()
        pendingPresentationTask = nil
    }

    func dismiss() {
        if isPresented, introPresentation.showsUpdate {
            defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesUpdate)
        }
        markIntroSeen()
    }

    /// A Vibes sheet the user opened was closed, so the introduction is done with. The update
    /// sheet was not part of it and keeps waiting for a later visit.
    func markIntroSeen() {
        cancelPendingPresentation()
        defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesIntro)
        isPresented = false
    }

    var isAutomaticPresentationEligible: Bool {
        forcedPresentation != nil || automaticPresentation != nil
    }

    var wantsPresentationOnEligibleLaunch: Bool {
        if forcedPresentation != nil || isUpdateEligible { return true }

        return hasSeenIntro == false && hasInteractedWithKeyVoxVibes == false
    }

    /// Settles who the one-time update sheet is for, as the app launches, so the answer comes
    /// from what someone had before this version and never from what they set up after it.
    /// Anyone who has not met Vibes yet, a new install included, gets the introduction instead.
    /// A launch before the device's first unlock can't read that history, so it settles nothing.
    func settleUpdateAudience() {
        guard isSavedStateReadable() else { return }
        guard defaults.object(forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesUpdate) == nil else { return }
        let alreadyKnowsVibes = hasSeenIntro
            || hasInteractedWithKeyVoxVibes
            || defaults.object(forKey: UserDefaultsKeys.App.vibesTrialStartedAt) != nil
            || hasPurchasedVibes
            || isVibesAIInstalled()
        defaults.set(alreadyKnowsVibes == false, forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesUpdate)
    }

    private var isUpdateEligible: Bool {
        settleUpdateAudience()
        return defaults.object(forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesUpdate) as? Bool == false
    }

    private var automaticPresentation: KeyVoxVibesSheetView.IntroPresentation? {
        if isUpdateEligible {
            return updatePresentation(hasPurchasedVibes: hasPurchasedVibes)
        }

        guard shouldShowOnNextEligibleLaunch == false,
              hasSeenIntro == false,
              hasInteractedWithKeyVoxVibes == false else {
            return nil
        }
        return .full
    }

    /// The sheet a development launch flag asks for on every launch. The introduction wins
    /// when several are set, then the update for people who did not buy Vibes.
    private var forcedPresentation: KeyVoxVibesSheetView.IntroPresentation? {
        if forcePresentation {
            return .full
        }

        if forceUpdatePresentation {
            return updatePresentation(hasPurchasedVibes: false)
        }

        if forcePurchasedUpdatePresentation {
            return updatePresentation(hasPurchasedVibes: true)
        }

        return nil
    }

    /// A sheet already open keeps its own pages.
    private func presentForcedSheetIfNeeded(_ presentation: KeyVoxVibesSheetView.IntroPresentation) {
        guard isPresented == false else { return }
        introPresentation = presentation
        isPresented = true
    }

    private func updatePresentation(hasPurchasedVibes: Bool) -> KeyVoxVibesSheetView.IntroPresentation {
        .update(hasPurchasedVibes: hasPurchasedVibes, isVibesAIInstalled: isVibesAIInstalled())
    }

    private var hasPurchasedVibes: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.isVibesUnlocked)
    }

    private var hasSeenIntro: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.hasSeenKeyVoxVibesIntro)
    }

    private var hasInteractedWithKeyVoxVibes: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.hasInteractedWithKeyVoxVibes)
    }

    private var shouldShowOnNextEligibleLaunch: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.shouldShowKeyVoxVibesIntroOnNextEligibleLaunch)
    }
}
