import KeyVoxTextComposition
import XCTest
@testable import KeyVox

final class PasteCaretTextTests: XCTestCase {
    private let fragments = [
        "word", "Then", "7", " ", "  ", "\n", "\r\n", "\t", ".", "-", "- ", "“", "\u{200B}", "\u{2028}",
        "é", "e\u{301}", "\u{301}", "👩‍👩‍👧", "🇪🇸", "漢字", "example.com", "https://example.com/path?q=1",
    ]

    func testTextAroundEveryCaretKeepsCompositionDecisions() {
        for value in documents() {
            for location in 0...value.utf16.count {
                let fullPrecedingText = String(decoding: value.utf16.prefix(location), as: UTF16.self)
                let fullFollowingText = String(decoding: value.utf16.dropFirst(location), as: UTF16.self)
                let precedingText = PasteCaretText.precedingWords(in: value, before: location)
                let followingText = PasteCaretText.followingWord(in: value, after: location)

                XCTAssertTrue(fullPrecedingText.utf16.reversed().starts(with: precedingText.utf16.reversed()))
                XCTAssertTrue(fullFollowingText.utf16.starts(with: followingText.utf16))
                XCTAssertEqual(
                    TextCompositionContext(precedingText: precedingText),
                    TextCompositionContext(precedingText: fullPrecedingText)
                )
                XCTAssertEqual(
                    resolution(before: followingText),
                    resolution(before: fullFollowingText)
                )
            }
        }
    }

    func testTextAroundCaretStopsAtNearbyWords() {
        let filler = String(repeating: "word ", count: 1_000)
        let value = filler + "last two," + " \n" + "next one " + filler
        let location = filler.utf16.count + "last two, \n".utf16.count

        XCTAssertEqual(PasteCaretText.precedingWords(in: value, before: location), "last two, \n")
        XCTAssertEqual(PasteCaretText.followingWord(in: value, after: location), "next ")
    }

    func testLinkAtCaretIsNeverCutShort() {
        let link = "https://example.com/" + String(repeating: "path/", count: 2_000)

        XCTAssertEqual(PasteCaretText.followingWord(in: " " + link, after: 0), " " + link)
        XCTAssertEqual(PasteCaretText.followingWord(in: " " + link + " end", after: 0), " " + link + " ")
    }

    func testNewlineChecksMatchCharacterByCharacterReading() {
        for value in documents() {
            let lengthWithoutNewlines = value.reduce(into: 0) { length, character in
                if isNewline(character) == false {
                    length += String(character).utf16.count
                }
            }
            for location in 0...value.utf16.count {
                XCTAssertEqual(
                    PasteCaretText.hasLength(location, withoutNewlinesIn: value),
                    location == lengthWithoutNewlines
                )

                let before = String(decoding: value.utf16.prefix(location), as: UTF16.self)
                let after = String(decoding: value.utf16.dropFirst(location), as: UTF16.self)
                for length in 0...min(3, location) {
                    let text = String(decoding: value.utf16.prefix(location).suffix(length), as: UTF16.self)
                    XCTAssertEqual(
                        PasteCaretText.isTextBeforeNewline(text, in: value, at: location),
                        text.isEmpty == false && before.hasSuffix(text) && after.first.map(isNewline) == true
                    )
                }
            }
        }
    }

    func testNewlineUnitsMatchTheSystemNewlineSet() {
        for unit in unichar.min...unichar.max {
            let isSystemNewline = Unicode.Scalar(unit).map(CharacterSet.newlines.contains) ?? false
            XCTAssertEqual(PasteCaretText.isNewline(unit), isSystemNewline)
        }
        for plane in UInt8(1)...16 {
            XCTAssertFalse(CharacterSet.newlines.hasMember(inPlane: plane))
        }
    }

    /// Every ordered pair of fragments, both in the middle of ordinary words and alone.
    private func documents() -> [String] {
        fragments.flatMap { first in
            fragments.flatMap { second in
                [first + second, "some words " + first + second + first + " more words\n"]
            }
        }
    }

    private func resolution(before followingText: String) -> TerminalPunctuationCompositionResult {
        TerminalPunctuationCompositionPolicy.resolve(
            text: "Done.",
            followingCharacter: followingText.first,
            followingNonWhitespaceCharacter: followingText.first { $0.isWhitespace == false },
            followingText: followingText
        )
    }

    private func isNewline(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy(CharacterSet.newlines.contains)
    }
}
