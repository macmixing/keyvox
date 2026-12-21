import Combine
import Foundation

/// Decides when the Scratch and Clips introduction shows. It takes the first visit to KeyVox that
/// the person starts themselves and that has settled with nothing else going on, shows once in
/// that visit, and is done with for good when it is closed on purpose or Scratch is opened. A
/// visit runs from KeyVox coming to the front until it goes to the background. A visit that a
/// route brought, that something else already has, or in which the person has moved on is passed
/// over and the introduction waits for a later one. While it waits, and for the rest of a visit
/// it showed in, the introductions after it in the lineup wait too.
@MainActor
final class ScratchClipsIntroController: ObservableObject {
    /// What the introduction needs to know about the visit under way.
    struct VisitContext: Equatable {
        let isAppActive: Bool
        /// The launch has decided what to show first.
        let isLaunchDestinationResolved: Bool
        /// Onboarding is complete and the tabs are on screen.
        let isMainInterfaceShown: Bool
        let isUpdateCheckRunning: Bool
        /// Something else is on screen over the tabs, or is due to be.
        let hasCompetingPresentation: Bool
        /// KeyVox is recording, transcribing, or playing Speak.
        let hasActiveCommunication: Bool
    }

    private enum Visit {
        /// The introduction may still show once the visit has settled.
        case waiting
        /// The introduction leaves this visit alone.
        case passedOver
        /// The introduction showed in this visit, which nothing else follows it in.
        case taken
    }

    @Published private(set) var isPresented = false

    private let guidanceStore: ScratchClipsGuidanceStore
    private let appTabRouter: AppTabRouter
    private var visit = Visit.waiting
    private var opensScratchAfterDismissal = false
    private var scratchOpenings: AnyCancellable?

    init(guidanceStore: ScratchClipsGuidanceStore, appTabRouter: AppTabRouter) {
        self.guidanceStore = guidanceStore
        self.appTabRouter = appTabRouter
        scratchOpenings = appTabRouter.$isScratchPresented
            .filter { $0 }
            .sink { [weak self] _ in self?.handleScratchOpened() }
    }

    /// Whether the introductions after this one in the lineup wait: it has not been done with
    /// yet, or it showed in this visit.
    var holdsLaterIntroductions: Bool {
        guidanceStore.hasCompletedDiscovery == false || visit == .taken
    }

    /// Shows the introduction once the visit has settled with nothing else going on. An unsettled
    /// visit, one whose launch or update check is still under way, is asked about again when that
    /// changes. A visit with something else going on is passed over. Recording, transcription, or
    /// Speak starting while the introduction shows closes it for a later visit.
    func evaluate(_ context: VisitContext) {
        if isPresented {
            if context.hasActiveCommunication {
                closeForLaterVisit()
            }
            return
        }
        guard visit == .waiting, guidanceStore.hasCompletedDiscovery == false else { return }
        guard context.isAppActive, context.isLaunchDestinationResolved else { return }
        guard context.isMainInterfaceShown,
              context.hasCompetingPresentation == false,
              context.hasActiveCommunication == false else {
            visit = .passedOver
            return
        }
        guard context.isUpdateCheckRunning == false else { return }

        visit = .taken
        isPresented = true
    }

    /// A route arrived. The visit it arrived in is passed over, and an introduction on screen
    /// closes for a later visit.
    func handleRouteArrival() {
        if visit == .waiting {
            visit = .passedOver
        }
        closeForLaterVisit()
    }

    /// The person changed tabs, so a visit still waiting to settle is passed over.
    func handleTabChange() {
        if visit == .waiting {
            visit = .passedOver
        }
    }

    /// KeyVox left the front, which ends the visit. An introduction left on screen keeps its visit.
    func handleAppDidEnterBackground() {
        visit = isPresented ? .taken : .waiting
    }

    /// Close was tapped: the introduction is done with for good.
    func close() {
        guidanceStore.completeDiscovery()
        isPresented = false
    }

    /// Open Scratch was tapped: the introduction closes, and Scratch opens once it has gone.
    func openScratch() {
        opensScratchAfterDismissal = true
        isPresented = false
    }

    /// The introduction went away without being closed on purpose, so it shows again in a later
    /// visit.
    func closeForLaterVisit() {
        opensScratchAfterDismissal = false
        isPresented = false
    }

    /// The introduction's sheet has gone from the screen.
    func sheetDidDismiss() {
        guard opensScratchAfterDismissal else { return }
        opensScratchAfterDismissal = false
        appTabRouter.openScratch()
    }

    /// Keeps the introductions after this one in the lineup waiting for a later visit, with what
    /// each has shown so far left as it is. The Speak paste page is a step someone needs, not an
    /// introduction, so one that is due keeps its turn.
    func holdLaterIntroductions(
        dictationShortcutSetup: DictationShortcutSetupIntroController,
        keyVoxVibes: KeyVoxVibesIntroController,
        keyVoxSpeak: KeyVoxSpeakIntroController
    ) {
        dictationShortcutSetup.cancelPendingPresentation()
        keyVoxVibes.markDeferredUntilNextEligibleLaunch()
        keyVoxVibes.cancelPendingPresentation()
        keyVoxSpeak.markDeferredUntilNextEligibleLaunch()
        if keyVoxSpeak.isPasteSetupDue == false {
            keyVoxSpeak.cancelPendingPresentation()
        }
    }

    private func handleScratchOpened() {
        guidanceStore.completeDiscovery()
        opensScratchAfterDismissal = false
        isPresented = false
    }
}
