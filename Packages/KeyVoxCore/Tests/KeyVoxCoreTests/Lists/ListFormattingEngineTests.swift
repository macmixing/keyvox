import Foundation
import XCTest
@testable import KeyVoxCore

final class ListFormattingEngineTests: LinguisticAnalyzerTestCase {
    func testFormatsDetectedList() {
        let engine = ListFormattingEngine()
        let text = "Need to do this one buy groceries two walk dog"

        let output = engine.formatIfNeeded(text, renderMode: .multiline)
        XCTAssertTrue(output.contains("1. Buy groceries"))
        XCTAssertTrue(output.contains("2. Walk dog"))
    }

    func testLeavesNonListTextUnchanged() {
        let engine = ListFormattingEngine()
        let text = "This is a normal sentence about version 1.2.3 only."

        let output = engine.formatIfNeeded(text, renderMode: .multiline)
        XCTAssertTrue(output == text)
    }

    func testLeavesSpokenVersionPhraseInProseUnchanged() {
        let engine = ListFormattingEngine()
        let text = "We're on an update branch which is one point zero point two just so you know."

        let output = engine.formatIfNeeded(text, renderMode: .multiline)
        XCTAssertEqual(output, text)
    }

    func testLeavesTextUnchangedWhenNumberingSkipsAhead() {
        let engine = ListFormattingEngine()
        let text = "Need to do this one buy groceries two walk dog four call mom"

        let output = engine.formatIfNeeded(text, renderMode: .multiline)
        XCTAssertEqual(output, text)
    }

    func testLeavesUncertainNumericRangeInProseUnchanged() {
        let engine = ListFormattingEngine()
        let text = """
        One thing real quickly, and that is just to adjust the size of the individual keys. Maybe like, I don't know two or three points taller. Something like that.
        """

        let output = engine.formatIfNeeded(text, renderMode: .multiline)
        XCTAssertEqual(output, text)
    }

    func testFormatsSpokenListBeforeTimePhraseTrailingSentence() {
        let engine = ListFormattingEngine()
        let text = "Please help me pick up a couple of things from the party store. One, party hats, two, kazoos, three, gift bags, and bring them to my house by about 5:00 PM tomorrow."

        let output = engine.formatIfNeeded(text, renderMode: .multiline)
        XCTAssertEqual(
            output,
            "Please help me pick up a couple of things from the party store:\n\n1. Party hats\n2. Kazoos\n3. Gift bags, and bring them to my house by about 5:00 PM tomorrow."
        )
    }

    func testPreservesTerminalPunctuationOnlyForLongerListItems() {
        let engine = ListFormattingEngine()
        let text = """
        1. Write the full summary.
        2. Walk dog.
        3. Double-check the release notes!
        """

        let output = engine.formatIfNeeded(text, renderMode: .multiline)
        XCTAssertEqual(
            output,
            "1. Write the full summary.\n2. Walk dog\n3. Double-check the release notes!"
        )
    }

    func testStripsStructuralCommaFromLongerSpokenListItem() {
        let engine = ListFormattingEngine()
        let text = "Need two things one write the full summary, two walk dog"

        let output = engine.formatIfNeeded(text, renderMode: .multiline)
        XCTAssertEqual(output, "Need two things:\n\n1. Write the full summary\n2. Walk dog")
    }
}
