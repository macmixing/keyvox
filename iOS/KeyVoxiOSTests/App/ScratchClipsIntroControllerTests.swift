import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct ScratchClipsIntroControllerTests {
    private typealias VisitContext = ScratchClipsIntroController.VisitContext

    /// A visit with KeyVox at the front, its tabs showing, and nothing else going on.
    private func visit(
        isAppActive: Bool = true,
        isLaunchDestinationResolved: Bool = true,
        isMainInterfaceShown: Bool = true,
        isUpdateCheckRunning: Bool = false,
        hasCompetingPresentation: Bool = false,
        hasActiveCommunication: Bool = false
    ) -> VisitContext {
        VisitContext(
            isAppActive: isAppActive,
            isLaunchDestinationResolved: isLaunchDestinationResolved,
            isMainInterfaceShown: isMainInterfaceShown,
            isUpdateCheckRunning: isUpdateCheckRunning,
            hasCompetingPresentation: hasCompetingPresentation,
            hasActiveCommunication: hasActiveCommunication
        )
    }

    private struct Fixture {
        let guidanceStore: ScratchClipsGuidanceStore
        let router: AppTabRouter
        let controller: ScratchClipsIntroController
    }

    private func makeFixture(defaults: UserDefaults? = nil) -> Fixture {
        let guidanceStore = ScratchClipsGuidanceStore(defaults: defaults ?? makeDefaults())
        let router = AppTabRouter()
        return Fixture(
            guidanceStore: guidanceStore,
            router: router,
            controller: ScratchClipsIntroController(guidanceStore: guidanceStore, appTabRouter: router)
        )
    }

    private func makeDefaults() -> UserDefaults {
        let suiteName = "ScratchClipsIntroControllerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    @Test func aSettledVisitShowsTheIntroduction() {
        let fixture = makeFixture()

        fixture.controller.evaluate(visit())

        #expect(fixture.controller.isPresented)
        #expect(fixture.guidanceStore.hasCompletedDiscovery == false)
    }

    @Test func anUnsettledVisitWaitsAndShowsOnceItSettles() {
        let fixture = makeFixture()

        fixture.controller.evaluate(visit(isLaunchDestinationResolved: false))
        fixture.controller.evaluate(visit(isAppActive: false))
        fixture.controller.evaluate(visit(isUpdateCheckRunning: true))
        #expect(fixture.controller.isPresented == false)

        fixture.controller.evaluate(visit())
        #expect(fixture.controller.isPresented)
    }

    @Test func aVisitWithSomethingElseGoingOnIsPassedOverUntilTheNextVisit() {
        for busyVisit in [
            visit(isMainInterfaceShown: false),
            visit(hasCompetingPresentation: true),
            visit(hasActiveCommunication: true),
        ] {
            let fixture = makeFixture()

            fixture.controller.evaluate(busyVisit)
            fixture.controller.evaluate(visit())
            #expect(fixture.controller.isPresented == false)
            #expect(fixture.guidanceStore.hasCompletedDiscovery == false)

            fixture.controller.handleAppDidEnterBackground()
            fixture.controller.evaluate(visit())
            #expect(fixture.controller.isPresented)
        }
    }

    @Test func aVisitARouteBroughtIsPassedOverUntilTheNextVisit() {
        let fixture = makeFixture()

        fixture.controller.handleRouteArrival()
        fixture.controller.evaluate(visit())
        #expect(fixture.controller.isPresented == false)

        fixture.controller.handleAppDidEnterBackground()
        fixture.controller.evaluate(visit())
        #expect(fixture.controller.isPresented)
    }

    @Test func changingTabsWhileTheVisitSettlesPassesItOver() {
        let fixture = makeFixture()

        fixture.controller.evaluate(visit(isUpdateCheckRunning: true))
        fixture.controller.handleTabChange()
        fixture.controller.evaluate(visit())

        #expect(fixture.controller.isPresented == false)
        #expect(fixture.guidanceStore.hasCompletedDiscovery == false)
    }

    @Test func aRouteClosesTheIntroductionForALaterVisit() {
        let fixture = makeFixture()
        fixture.controller.evaluate(visit())

        fixture.controller.handleRouteArrival()
        fixture.controller.sheetDidDismiss()

        #expect(fixture.controller.isPresented == false)
        #expect(fixture.guidanceStore.hasCompletedDiscovery == false)
        #expect(fixture.router.isScratchPresented == false)

        fixture.controller.evaluate(visit())
        #expect(fixture.controller.isPresented == false)

        fixture.controller.handleAppDidEnterBackground()
        fixture.controller.evaluate(visit())
        #expect(fixture.controller.isPresented)
    }

    @Test func recordingOrSpeakStartingClosesTheIntroductionForALaterVisit() {
        let fixture = makeFixture()
        fixture.controller.evaluate(visit())

        fixture.controller.evaluate(visit(hasActiveCommunication: true))

        #expect(fixture.controller.isPresented == false)
        #expect(fixture.guidanceStore.hasCompletedDiscovery == false)
    }

    @Test func closingRetiresTheIntroductionOnEveryLaterLaunch() {
        let defaults = makeDefaults()
        let fixture = makeFixture(defaults: defaults)
        fixture.controller.evaluate(visit())

        fixture.controller.close()
        fixture.controller.sheetDidDismiss()

        #expect(fixture.controller.isPresented == false)
        #expect(fixture.router.isScratchPresented == false)

        let nextLaunch = makeFixture(defaults: defaults)
        nextLaunch.controller.evaluate(visit())
        #expect(nextLaunch.controller.isPresented == false)
    }

    @Test func openScratchOpensScratchOnceTheSheetHasGoneAndRetiresTheIntroduction() {
        let fixture = makeFixture()
        fixture.controller.evaluate(visit())

        fixture.controller.openScratch()
        #expect(fixture.controller.isPresented == false)
        #expect(fixture.router.isScratchPresented == false)

        fixture.controller.sheetDidDismiss()
        #expect(fixture.router.isScratchPresented)
        #expect(fixture.guidanceStore.hasCompletedDiscovery)
    }

    @Test func openingScratchAnyOtherWayRetiresTheIntroduction() {
        let fixture = makeFixture()

        fixture.router.openScratch()
        fixture.router.isScratchPresented = false
        fixture.controller.handleAppDidEnterBackground()
        fixture.controller.evaluate(visit())

        #expect(fixture.guidanceStore.hasCompletedDiscovery)
        #expect(fixture.controller.isPresented == false)
    }

    @Test func laterIntroductionsWaitUntilItIsDoneWithAndForTheRestOfItsVisit() {
        let fixture = makeFixture()
        #expect(fixture.controller.holdsLaterIntroductions)

        fixture.controller.evaluate(visit())
        fixture.controller.close()
        #expect(fixture.controller.holdsLaterIntroductions)

        fixture.controller.handleAppDidEnterBackground()
        #expect(fixture.controller.holdsLaterIntroductions == false)
    }
}
