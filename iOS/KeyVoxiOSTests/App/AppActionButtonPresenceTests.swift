import Testing
@testable import KeyVox_iOS

struct AppActionButtonPresenceTests {
    @Test func onlyAnIPhoneWithoutAHingeHasAnActionButton() {
        #expect(AppActionButtonPresence.hasActionButton(isPad: false, hasHinge: false))
        #expect(AppActionButtonPresence.hasActionButton(isPad: false, hasHinge: true) == false)
        #expect(AppActionButtonPresence.hasActionButton(isPad: true, hasHinge: false) == false)
        #expect(AppActionButtonPresence.hasActionButton(isPad: true, hasHinge: true) == false)
    }
}
