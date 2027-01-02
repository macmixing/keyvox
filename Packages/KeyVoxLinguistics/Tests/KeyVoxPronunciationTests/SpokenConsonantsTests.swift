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

    func testTheDifferingShareCountsOtherMissingAndAddedConsonants() {
        let word = SpokenConsonants([.s, .ah, .l, .ah, .m, .ah, .n])
        XCTAssertEqual(word.differingShare(from: SpokenConsonants([.z, .iy, .l, .m, .ow, .n])), 0)
        XCTAssertEqual(word.differingShare(from: SpokenConsonants([.s, .ah, .k, .ah, .m, .ah, .n])), 0.25)
        for other in [SpokenConsonants([.s, .ah, .l, .ah, .n]), SpokenConsonants([.s, .l, .m, .n, .k])] {
            let share = word.differingShare(from: other)
            XCTAssertEqual(share, other.differingShare(from: word))
            XCTAssertGreaterThan(share, 0)
            XCTAssertLessThan(share, 0.5)
        }
        XCTAssertEqual(SpokenConsonants([.ah]).differingShare(from: SpokenConsonants([.iy])), 0)
    }
}
