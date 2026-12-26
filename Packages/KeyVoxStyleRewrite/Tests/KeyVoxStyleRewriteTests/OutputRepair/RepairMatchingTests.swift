import XCTest
@testable import KeyVoxStyleRewrite

final class RepairMatchingTests: XCTestCase {
    func testMatchesFollowTheLongestSharedSequence() {
        XCTAssertEqual(matches("a b c d", "a c d"), [0: 0, 2: 1, 3: 2])
        XCTAssertEqual(matches("a b c d", "a x b y d"), [0: 0, 1: 2, 3: 4])
        XCTAssertEqual(matches("a b", "c d"), [:])
        XCTAssertEqual(matches("a b", ""), [:])
    }

    func testEquallyLongMatchesSkipTheOriginalWordFirst() {
        XCTAssertEqual(matches("a b", "b a"), [1: 0])
        XCTAssertEqual(matches("x a b", "x b a"), [0: 0, 2: 1])
    }

    func testRepeatedWordsPairFromTheStart() {
        XCTAssertEqual(matches("a a a", "a a"), [0: 0, 1: 1])
        XCTAssertEqual(matches("a a", "a a a"), [0: 0, 1: 1])
    }

    func testEveryShortPairOfTextsMatchesTheFullTable() {
        let words = ["a", "b", "c"]
        var longest = [""]
        var texts = longest
        for _ in 0..<4 {
            longest = longest.flatMap { text in words.map { "\(text) \($0)" } }
            texts += longest
        }

        for original in texts {
            for rewritten in texts {
                XCTAssertEqual(
                    matches(original, rewritten),
                    fullTableMatches(original.split(separator: " "), rewritten.split(separator: " ")),
                    "\(original) | \(rewritten)"
                )
            }
        }
    }

    /// The textbook longest shared sequence, skipping the original word first when both ways are equally long.
    private func fullTableMatches(_ original: [Substring], _ rewritten: [Substring]) -> [Int: Int] {
        var lengths = Array(repeating: Array(repeating: 0, count: rewritten.count + 1), count: original.count + 1)
        for row in original.indices.reversed() {
            for column in rewritten.indices.reversed() {
                lengths[row][column] = original[row] == rewritten[column]
                    ? lengths[row + 1][column + 1] + 1
                    : max(lengths[row + 1][column], lengths[row][column + 1])
            }
        }

        var matches: [Int: Int] = [:]
        var row = 0
        var column = 0
        while row < original.count, column < rewritten.count {
            if original[row] == rewritten[column] {
                matches[row] = column
                row += 1
                column += 1
            } else if lengths[row + 1][column] >= lengths[row][column + 1] {
                row += 1
            } else {
                column += 1
            }
        }
        return matches
    }

    private func matches(_ original: String, _ rewritten: String) -> [Int: Int] {
        RepairMatching.matchOriginalTokens(
            RepairTokenization.wordTokens(in: original),
            to: RepairTokenization.wordTokens(in: rewritten)
        )
    }
}
