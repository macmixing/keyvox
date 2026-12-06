import Combine
import Foundation

@MainActor
final class DictationShortcutSetupIntroController: ObservableObject {
    @Published private(set) var isPresented = false
    private(set) var hasPresentedThisLaunch = false

    private let defaults: UserDefaults
    private let presentationDelayNanoseconds: UInt64
    private var pendingPresentationTask: Task<Void, Never>?

    init(
        defaults: UserDefaults,
        presentationDelayNanoseconds: UInt64 = 1_500_000_000
    ) {
        self.defaults = defaults
        self.presentationDelayNanoseconds = presentationDelayNanoseconds
    }

    var wantsPresentationOnEligibleLaunch: Bool {
        hasSeenIntro == false
    }

    /// Returns a function that waits for the scheduled presentation task to finish.
    @discardableResult
    func schedulePresentationIfEligible(
        onboardingStore: OnboardingStore
    ) -> (@Sendable () async -> Void)? {
        guard onboardingStore.hasCompletedOnboarding else { return nil }
        guard onboardingStore.hasCompletedOnboardingThisLaunch == false else { return nil }
        guard hasSeenIntro == false else { return nil }
        guard isPresented == false else { return nil }
        guard pendingPresentationTask == nil else { return nil }

        let presentationTask = Task { @MainActor [weak self, weak onboardingStore] in
            guard let self, let onboardingStore else { return }
            defer { pendingPresentationTask = nil }
            try? await Task.sleep(nanoseconds: presentationDelayNanoseconds)
            guard Task.isCancelled == false else { return }
            guard onboardingStore.hasCompletedOnboarding else { return }
            guard onboardingStore.hasCompletedOnboardingThisLaunch == false else { return }
            guard hasSeenIntro == false else { return }

            hasPresentedThisLaunch = true
            isPresented = true
        }
        pendingPresentationTask = presentationTask
        return { await presentationTask.value }
    }

    func markHandled() {
        cancelPendingPresentation()
        defaults.set(true, forKey: UserDefaultsKeys.App.hasSeenDictationShortcutSetup)
        isPresented = false
    }

    func cancelPendingPresentation() {
        pendingPresentationTask?.cancel()
        pendingPresentationTask = nil
    }

    private var hasSeenIntro: Bool {
        defaults.bool(forKey: UserDefaultsKeys.App.hasSeenDictationShortcutSetup)
    }
}
