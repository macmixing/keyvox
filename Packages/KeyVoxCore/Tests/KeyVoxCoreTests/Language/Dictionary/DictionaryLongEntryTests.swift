import KeyVoxPronunciation
import XCTest
@testable import KeyVoxCore

@MainActor
final class DictionaryLongEntryTests: LinguisticAnalyzerTestCase {
    private let title = "Snow White and the Seven Dwarfs"

    func testRestoresLongEntriesAnywhereInTheText() async {
        for surroundings in ["%", "We saw % twice.", "(%)", "“%”", "% %"] {
            XCTAssertEqual(
                apply([title], to: surroundings.replacingOccurrences(of: "%", with: title.lowercased())),
                surroundings.replacingOccurrences(of: "%", with: title)
            )
        }
    }

    func testMatchesWordsThatSoundLikeTheEntry() async {
        XCTAssertEqual(
            apply(["The Knight Who Could Not Sleep"], to: "Read the night who could knot sleep."),
            "Read The Knight Who Could Not Sleep."
        )
    }

    func testMatchesEitherSpellingOfANumberButNotAnotherNumber() async {
        XCTAssertEqual(apply([title], to: "snow white and the 7 dwarfs"), title)
        XCTAssertEqual(
            apply(["The 39 Steps to the Top"], to: "the thirty nine steps to the top"),
            "The 39 Steps to the Top"
        )
        XCTAssertEqual(apply([title], to: "snow white and the 8 dwarfs"), "snow white and the 8 dwarfs")
    }

    func testLeavesOtherWordsAndSeparateSentencesAlone() async {
        for text in ["snow white and the seven giants", "It was snow white. And the seven dwarfs left."] {
            XCTAssertEqual(apply([title], to: text), text)
        }
    }

    func testPrefersTheLongestEntry() async {
        let sequel = title + " Return"
        XCTAssertEqual(apply([title, sequel, "Snow White"], to: sequel.lowercased()), sequel)
    }

    private func apply(_ phrases: [String], to text: String) -> String {
        let matcher = DictionaryMatcher()
        matcher.rebuildIndex(entries: phrases.map { DictionaryEntry(phrase: $0) })
        return matcher.apply(to: text).text
    }
}
