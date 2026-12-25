import KeyVoxTextComposition
import XCTest
@testable import KeyVox

final class PasteCaretTextTests: XCTestCase {
    private let fragments = [
        "word", "Then", "7", " ", "  ", "\n", "\r\n", "\t", ".", "-", "- ", "“", "\u{200B}", "\u{2028}",
        "é", "e\u{301}", "\u{301}", "👩‍👩‍👧", "🇪🇸", "漢字", "e\u{301}\u{200D}", "سلام", "שלום", "\u{200F}", "\u{A0}", "example.com",
        "https://example.com/path?q=1",
    ]

    func testShortenedTextAroundEveryCaretKeepsCompositionDecisions() {
        for value in documents() {
            // Accessibility can report a caret outside the text, or in the middle of a character.
            for location in -1...value.utf16.count + 1 {
                assertSameDecisions(in: value, at: location, completeTextLength: 0)
            }
        }
    }

    func testLargeDocumentKeepsCompositionDecisions() {
        let filler = String(repeating: "Words fill the page 👍🏽 ", count: 200)
        for value in fragments.map({ filler + $0 + filler }) {
            let edge = filler.utf16.count
            for location in [-1, 0, 1, edge, edge + 1, value.utf16.count - 1, value.utf16.count, .max] {
                assertSameDecisions(in: value, at: location, completeTextLength: PasteCaretText.completeTextLength)
            }
        }
    }

    func testShortTextIsPassedOnComplete() {
        let half = String(repeating: "a b ", count: PasteCaretText.completeTextLength / 4)
        let value = half + half

        XCTAssertEqual(PasteCaretText.precedingText(in: value, before: half.utf16.count), half)
        XCTAssertEqual(PasteCaretText.followingText(in: value, after: half.utf16.count), half)
        XCTAssertEqual(PasteCaretText.precedingText(in: "", before: 5), "")
        XCTAssertEqual(PasteCaretText.followingText(in: "", after: 5), "")
    }

    func testLargeDocumentIsShortened() {
        let filler = String(repeating: "word ", count: 10_000)
        let location = filler.utf16.count
        let precedingText = PasteCaretText.precedingText(in: filler + filler, before: location)
        let followingText = PasteCaretText.followingText(in: filler + filler, after: location)

        for text in [precedingText, followingText] {
            XCTAssertGreaterThanOrEqual(text.utf16.count, PasteCaretText.completeTextLength)
            XCTAssertLessThan(text.utf16.count, 2 * PasteCaretText.completeTextLength)
        }
    }

    func testTextIsOnlyShortenedBeforeAPlainWord() {
        let filler = String(repeating: " word", count: 1_000)
        let longLink = "https://example.com/" + String(repeating: "path/", count: 2_000)

        for word in ["word", "Word.", "42,", ",", "naïve", "漢字"] {
            let value = " " + word + filler
            XCTAssertNotEqual(PasteCaretText.followingText(in: value, after: 0), value, word)
        }
        for word in ["example.com", "mail@example.com", "\\\\server\\share", "word…)", "\u{200F}word", "👍🏽", longLink] {
            let value = " " + word + filler
            XCTAssertEqual(PasteCaretText.followingText(in: value, after: 0), value, word)
        }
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

    private func assertSameDecisions(in value: String, at location: Int, completeTextLength: Int) {
        let offset = min(max(0, location), value.utf16.count)
        let fullPrecedingText = String(decoding: value.utf16.prefix(offset), as: UTF16.self)
        let fullFollowingText = String(decoding: value.utf16.dropFirst(offset), as: UTF16.self)
        let precedingText = PasteCaretText.precedingText(
            in: value,
            before: location,
            completeTextLength: completeTextLength
        )
        let followingText = PasteCaretText.followingText(
            in: value,
            after: location,
            completeTextLength: completeTextLength
        )

        XCTAssertTrue(fullPrecedingText.utf16.reversed().starts(with: precedingText.utf16.reversed()))
        XCTAssertTrue(fullFollowingText.utf16.starts(with: followingText.utf16))
        XCTAssertEqual(
            TextCompositionContext(precedingText: precedingText),
            TextCompositionContext(precedingText: fullPrecedingText)
        )
        XCTAssertEqual(resolution(before: followingText), resolution(before: fullFollowingText))
    }

    /// Every ordered pair of fragments, both in the middle of ordinary words and alone.
    private func documents() -> [String] {
        [""] + fragments.flatMap { first in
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
