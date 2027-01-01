import KeyVoxPronunciation
import XCTest

final class DictionaryTextNormalizationTests: XCTestCase {
    func testLettersAndApostrophesNormalizeToTheirPlainSpelling() {
        let pairs = [
            ("Weiß", "weiss"), ("WEIẞ", "weiss"), ("Cœur", "coeur"), ("Ægir", "aegir"), ("Søren", "soren"),
            ("Łukasz", "lukasz"), ("Đorđe", "dorde"), ("Þór", "thor"), ("Işık", "isik"), ("O’Brien", "o'brien"),
        ]
        for (input, expected) in pairs {
            XCTAssertEqual(DictionaryTextNormalization.normalizedPhrase(input), expected)
            XCTAssertEqual(DictionaryTextNormalization.normalizedToken(input), expected)
        }
    }

    func testDuplicateEntryKeyTellsPlainSpellingsApart() {
        XCTAssertEqual(
            DictionaryTextNormalization.duplicateEntryKey("Cue  Board!"),
            DictionaryTextNormalization.duplicateEntryKey("cue board")
        )
        for (entry, other) in [("Weiß", "Weiss"), ("O’Brien", "O'Brien")] {
            XCTAssertNotEqual(
                DictionaryTextNormalization.duplicateEntryKey(entry),
                DictionaryTextNormalization.duplicateEntryKey(other)
            )
        }
    }
}
