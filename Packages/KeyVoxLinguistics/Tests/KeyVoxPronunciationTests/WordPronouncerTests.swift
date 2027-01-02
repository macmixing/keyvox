import XCTest
@testable import KeyVoxPronunciation

final class WordPronouncerTests: XCTestCase {
    private let pronouncer = WordPronouncer(lexicon: PronunciationLexicon.shared)

    func testConsonantSignaturesAreNotPhonemes() {
        let pronunciations = ["whole": "HH-OW-L", "noted": "N-OW-T-#-note", "signature": "SGNTR", "letter": "K"]
        let pronouncer = WordPronouncer(lexicon: PronunciationLexicon(
            pronunciationLookup: PronunciationLookup(pronunciationsByWord: pronunciations),
            commonWords: []
        ))
        XCTAssertEqual(pronouncer.listedPhonemes(for: "whole"), [.hh, .ow, .l])
        XCTAssertEqual(pronouncer.listedPhonemes(for: "noted"), [.n, .ow, .t])
        XCTAssertNil(pronouncer.listedPhonemes(for: "signature"))
        XCTAssertNil(pronouncer.listedPhonemes(for: "letter"))
    }

    func testEntryInCapitalsIsSpelledOrReadAsAWord() {
        let readings = pronouncer.readings(ofPhrase: "NATO")
        XCTAssertTrue(readings.contains([.n, .ey, .t, .ow]))
        XCTAssertTrue(readings.contains([.eh, .n, .ey, .t, .iy, .ow]))
    }

    func testCapitalsAndDigitsSplitAnEntryIntoItsWords() {
        XCTAssertEqual(pronouncer.readings(ofPhrase: "RedBook").first, [.r, .eh, .d, .b, .uh, .k])
        XCTAssertEqual(pronouncer.readings(ofPhrase: "Red2").first, [.r, .eh, .d, .t, .uw])
    }

    func testWordInCapitalsIsSpelledOnlyWhereCapitalsAreMeant() {
        XCTAssertEqual(
            pronouncer.heardPhonemes(for: "FBI", normalized: "fbi", capitalsAreMeant: true),
            [.eh, .f, .b, .iy, .ay]
        )
        XCTAssertEqual(
            pronouncer.heardPhonemes(for: "RED", normalized: "red", capitalsAreMeant: false),
            [.r, .eh, .d]
        )
    }

    func testPhraseWhoseLettersAreAllNamedIsAnAbbreviation() {
        for phrase in ["FBI", "npm", "mRNA", "GPT-4"] { XCTAssertTrue(WordPronouncer.isAbbreviation(phrase: phrase)) }
        for phrase in ["Red", "FBI agent", "4"] { XCTAssertFalse(WordPronouncer.isAbbreviation(phrase: phrase)) }
    }
}
