import Foundation
import Testing
@testable import KeyVox_iOS

struct ScratchURLRouteTests {
    @Test func opensScratchAtTheHostRoot() {
        #expect(KeyVoxURLRoute(url: URL(string: "keyvoxios://scratch")!) == .openScratch)
        #expect(KeyVoxURLRoute(url: URL(string: "keyvoxios://scratch/other")!) == nil)
    }
}
