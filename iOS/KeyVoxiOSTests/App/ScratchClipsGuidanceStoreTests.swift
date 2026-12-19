import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct ScratchClipsGuidanceStoreTests {
    private func makeDefaults() -> UserDefaults {
        let suiteName = "ScratchClipsGuidanceStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    @Test func theCardOfferingToolbarSetupShowsAfterEveryNewClipUntilItIsClosed() {
        let defaults = makeDefaults()
        let store = ScratchClipsGuidanceStore(defaults: defaults)

        #expect(store.showsClipSavedCard(offeringToolbarSetup: true))

        store.recordClipSavedCardShown()

        #expect(store.showsClipSavedCard(offeringToolbarSetup: true))

        store.recordClipSavedSetupCardClosed()

        #expect(store.showsClipSavedCard(offeringToolbarSetup: true) == false)
        #expect(ScratchClipsGuidanceStore(defaults: defaults).showsClipSavedCard(offeringToolbarSetup: true) == false)
    }

    @Test func theCardWithoutToolbarSetupShowsOnlyIfTheCardNeverShowed() {
        let defaults = makeDefaults()
        let store = ScratchClipsGuidanceStore(defaults: defaults)

        #expect(store.showsClipSavedCard(offeringToolbarSetup: false))

        store.recordClipSavedCardShown()

        #expect(store.showsClipSavedCard(offeringToolbarSetup: false) == false)
        #expect(ScratchClipsGuidanceStore(defaults: defaults).showsClipSavedCard(offeringToolbarSetup: false) == false)
    }

    @Test func closingTheCardOfferingToolbarSetupLeavesTheOtherCardToShowOnce() {
        let store = ScratchClipsGuidanceStore(defaults: makeDefaults())

        store.recordClipSavedSetupCardClosed()

        #expect(store.showsClipSavedCard(offeringToolbarSetup: false))
    }
}
