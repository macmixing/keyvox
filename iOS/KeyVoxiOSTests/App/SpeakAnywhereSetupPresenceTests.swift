import Testing
@testable import KeyVox_iOS

@MainActor
struct SpeakAnywhereSetupPresenceTests {
    @Test func aSetupShowsFromItsAppearanceUntilItGoesAway() {
        let presence = SpeakAnywhereSetupPresence()
        #expect(presence.isShowing == false)

        presence.setupDidAppear()
        #expect(presence.isShowing)

        presence.setupDidDisappear()
        #expect(presence.isShowing == false)
    }

    @Test func oneSetupGoingAwayLeavesAnotherShowing() {
        let presence = SpeakAnywhereSetupPresence()
        presence.setupDidAppear()
        presence.setupDidAppear()

        presence.setupDidDisappear()
        #expect(presence.isShowing)

        presence.setupDidDisappear()
        presence.setupDidDisappear()
        #expect(presence.isShowing == false)
    }
}
