import XCTest
@testable import KeyVoxPronunciation

final class SpokenConsonantsTests: XCTestCase {
    func testSoundsThatComeAndGoDoNotCount() {
        // Voicing, a glide, an "r" after a vowel, and a consonant two words share.
        XCTAssertEqual(SpokenConsonants([.b, .aa, .r, .d]), SpokenConsonants([.p, .aa, .t, .t, .y, .ah]))
        XCTAssertNotEqual(SpokenConsonants([.r, .ey, .t]), SpokenConsonants([.ey, .t]))
    }

    func testAnRAtTheStartAlwaysCounts() {
        XCTAssertNotEqual(SpokenConsonants([.r, .n, .ey, .t]), SpokenConsonants([.n, .ey, .t]))
        XCTAssertEqual(SpokenConsonants([.aa, .r, .n, .ey, .t]), SpokenConsonants([.aa, .n, .ey, .t]))
    }

    func testConsonantsMustFollowInOrder() {
        let entry = SpokenConsonants([.s, .ah, .l, .ah, .m, .ah, .n])
        XCTAssertTrue(SpokenConsonants([.s, .ah, .m, .ah, .n]).areWithin(entry))
        XCTAssertFalse(SpokenConsonants([.m, .ah, .s, .ah, .n]).areWithin(entry))
        XCTAssertFalse(SpokenConsonants([.s, .ah, .l, .ah, .k]).areWithin(entry))
    }
}
