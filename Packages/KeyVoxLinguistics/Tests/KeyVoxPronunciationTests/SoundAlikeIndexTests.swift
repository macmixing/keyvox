import XCTest
@testable import KeyVoxPronunciation

final class SoundAlikeIndexTests: XCTestCase {
    func testClosestPhraseComesWithItsRunnerUp() throws {
        let index = SoundAlikeIndex(readingsByPhrase: [[[.k, .ae, .t]], [[.b, .ae, .t], [.k, .ae, .d]], [[.sh, .uw, .z]]])
        let match = try XCTUnwrap(index.closest(to: [.k, .ae, .t], minimumSimilarity: 0.5))
        XCTAssertEqual(match.candidates.map(\.phrase), [0])
        XCTAssertEqual(match.similarity, 1)
        XCTAssertEqual(match.candidates.map(\.isLikeliestReading), [true])
        XCTAssertGreaterThan(match.runnerUpSimilarity, 0.5)
        XCTAssertLessThan(match.runnerUpSimilarity, 1)
    }

    func testLessLikelyReadingIsReported() throws {
        let index = SoundAlikeIndex(readingsByPhrase: [[[.b, .ae, .t], [.k, .ae, .d]]])
        let match = try XCTUnwrap(index.closest(to: [.k, .ae, .d], minimumSimilarity: 1))
        XCTAssertEqual(match.candidates.map(\.isLikeliestReading), [false])
    }

    func testPhrasesThatSoundTheSameAreAllCandidates() throws {
        let index = SoundAlikeIndex(readingsByPhrase: [[[.k, .ae, .t]], [[.b, .ae, .t], [.k, .ae, .t]], [[.sh, .uw, .z]]])
        let match = try XCTUnwrap(index.closest(to: [.k, .ae, .t], minimumSimilarity: 0.5))
        XCTAssertEqual(match.candidates.map(\.phrase), [0, 1])
        XCTAssertLessThan(match.runnerUpSimilarity, 1)
    }

    func testWorseReadingOfACandidateIsNoRunnerUp() throws {
        let index = SoundAlikeIndex(readingsByPhrase: [[[.t, .ae, .t]], [[.sh, .ae, .t], [.t, .ae, .t]]])
        let match = try XCTUnwrap(index.closest(to: [.d, .ae, .t], minimumSimilarity: 0.1))
        XCTAssertEqual(match.candidates.map(\.phrase), [0, 1])
        XCTAssertEqual(match.runnerUpSimilarity, 0)
    }

    func testPhrasesEquallyCloseThatSoundDifferentAreRivals() throws {
        let index = SoundAlikeIndex(readingsByPhrase: [[[.ah, .t, .ah, .s]], [[.ah, .s, .ah, .t]]])
        let match = try XCTUnwrap(index.closest(to: [.ah, .t, .ah, .t], minimumSimilarity: 0.1))
        XCTAssertEqual(match.candidates.map(\.phrase), [0, 1])
        XCTAssertEqual(match.runnerUpSimilarity, match.similarity)
    }

    /// The shortcuts that rule phrases out must never rule out one that is close enough.
    func testShortcutsFindWhatAFullComparisonFinds() {
        var random = SeededGenerator()
        let phrases = (0..<60).map { _ in Self.randomPhonemes(using: &random) }
        let index = SoundAlikeIndex(readingsByPhrase: phrases.map { [$0] })
        for _ in 0..<300 {
            let heard = Self.randomPhonemes(using: &random)
            let similarities = phrases.map { Self.similarity(heard, $0) }
            for minimum in [0.4, 0.6, 0.8] {
                let closest = index.closest(to: heard[...], minimumSimilarity: minimum)
                let expected = similarities.max().flatMap { $0 >= minimum ? $0 : nil }
                XCTAssertEqual(closest?.similarity ?? 0, expected ?? 0, accuracy: 1e-9)
                let alone = index.closest(to: heard[...], minimumSimilarity: minimum, findsRunnerUp: false)
                XCTAssertEqual(alone?.similarity, closest?.similarity)
                XCTAssertEqual(alone?.candidates.map(\.phrase), closest?.candidates.map(\.phrase))
                XCTAssertEqual(index.hasMatch(for: heard[...]) { _ in minimum }, expected != nil)
            }
        }
    }

    private static func randomPhonemes(using random: inout SeededGenerator) -> [Phoneme] {
        // Few different phonemes, so that many pairs are close.
        let phonemes: [Phoneme] = [.ah, .ih, .iy, .er, .t, .d, .s, .n, .w, .r, .l, .hh]
        return (0..<Int.random(in: 1...9, using: &random)).map { _ in phonemes.randomElement(using: &random)! }
    }

    private static func similarity(_ first: [Phoneme], _ second: [Phoneme]) -> Double {
        var row = second.reduce(into: [Int32(0)]) { $0.append($0.last! + PhonemeCosts.gaps[Int($1.rawValue)]) }
        for phoneme in first {
            let gap = PhonemeCosts.gaps[Int(phoneme.rawValue)]
            var next = [row[0] + gap]
            for (index, other) in second.enumerated() {
                let pair = Int(phoneme.rawValue) * PhonemeCosts.count + Int(other.rawValue)
                next.append(min(
                    row[index] + PhonemeCosts.substitutions[pair],
                    row[index + 1] + gap,
                    next[index] + PhonemeCosts.gaps[Int(other.rawValue)]
                ))
            }
            row = next
        }
        return 1 - Double(row[second.count]) / Double(max(first.count, second.count) * Int(PhonemeCosts.whole))
    }

    private struct SeededGenerator: RandomNumberGenerator {
        private var state: UInt64 = 0x9E37_79B9_7F4A_7C15

        mutating func next() -> UInt64 {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return state
        }
    }
}
