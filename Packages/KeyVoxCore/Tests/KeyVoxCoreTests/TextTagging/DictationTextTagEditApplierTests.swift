import Foundation
import KeyVoxCore
import XCTest

final class DictationTextTagEditApplierTests: XCTestCase {
    private func input(_ text: String, locks: [NSRange] = []) -> DictationTextTaggerInput {
        DictationTextTaggerInput(text: text, localeContext: .init(), lockedRanges: locks)
    }

    func testNoOpReturnsNoEditsAndPreservesOriginalBytes() {
        let source = input("  🧭 e\u{301}.\n\nX\t")
        let tagger: any DictationTextTagging = NoOpDictationTextTagger()
        let edits = tagger.tag(source)
        XCTAssertTrue(edits.isEmpty)
        let output = DictationTextTagEditApplier.apply(edits, to: source)
        XCTAssertEqual(Array(output.utf8), Array(source.text.utf8))
    }

    func testOriginalWordIndicesSurviveMixedEditsAndKeptSeams() {
        let inline = input("🧭 «a»! B c d? E f. g h i ß.")
        let paragraphs = input("🧭 «a»! B c d?\n\nE f.\n\ng h i ß.")
        let edits: [DictationTextTagEdit] = [
            .setCasing(wordIndex: 0, casing: .allCaps),
            .setCasing(wordIndex: 1, casing: .lowercase),
            .setCasing(wordIndex: 3, casing: .allCaps),
            .replaceBoundary(wordIndex: 4, replacement: .comma),
            .setCasing(wordIndex: 5, casing: .allCaps),
            .setCasing(wordIndex: 6, casing: .capitalized),
            .setCasing(wordIndex: 9, casing: .allCaps)
        ]
        let result = DictationTextTagEditApplier.apply(edits, inline: inline, paragraphs: paragraphs)
        XCTAssertEqual(result.inlineText, "🧭 «A»! b c D, E F. G h i SS.")
        XCTAssertEqual(result.paragraphsText, "🧭 «A»! b c D, E F.\n\nG h i SS.")
    }

    func testBoundaryAndCasingAreIndependent() {
        let source = input("A.\n\nB’CD? ßXY! É")
        let edits: [DictationTextTagEdit] = [
            .replaceBoundary(wordIndex: 1, replacement: .space),
            .setCasing(wordIndex: 1, casing: .capitalized),
            .setCasing(wordIndex: 2, casing: .capitalized),
            .replaceBoundary(wordIndex: 3, replacement: .comma)
        ]
        XCTAssertEqual(DictationTextTagEditApplier.apply(edits, to: source), "A B’cd? Ssxy, É")
    }

    func testOneSidedSeparatorAndWordLocksProtectBothTexts() {
        let inline = input("a. b c d", locks: [NSRange(location: 7, length: 1)])
        let paragraphs = input("a.\n\nb\n\nc d", locks: [NSRange(location: 3, length: 1)])
        let edits: [DictationTextTagEdit] = [
            .replaceBoundary(wordIndex: 1, replacement: .space),
            .setCasing(wordIndex: 3, casing: .allCaps)
        ]
        let result = DictationTextTagEditApplier.apply(edits, inline: inline, paragraphs: paragraphs)
        XCTAssertEqual(result.inlineText, inline.text)
        XCTAssertEqual(result.paragraphsText, paragraphs.text)
    }

    func testInvalidOrProtectedEditsLeaveOriginalBytesIntact() {
        let source = input("a... b… c, d e\u{301} 🧭")
        let edits: [DictationTextTagEdit] = [
            .replaceBoundary(wordIndex: 1, replacement: .comma),
            .setCasing(wordIndex: 1, casing: .allCaps),
            .setCasing(wordIndex: -1, casing: .capitalized),
            .replaceBoundary(wordIndex: .max, replacement: .space)
        ]
        let result = DictationTextTagEditApplier.apply(edits, to: source)
        XCTAssertEqual(Array(result.utf8), Array(source.text.utf8))
    }

    func testLexiconKeepsAnEdgeApostropheWithItsWord() {
        let source = input("’A b")
        let edits: [DictationTextTagEdit] = [.setCasing(wordIndex: 0, casing: .capitalized)]
        let keys: Set<String> = ["'a"]
        XCTAssertEqual(DictationTextTagEditApplier.apply(edits, to: source), "’A b")
        XCTAssertEqual(DictationTextTagEditApplier.apply(edits, to: source, includesApostrophe: keys.contains), "’a b")
    }

    func testDivergentWordSequencesRejectPairedMapping() {
        let edits: [DictationTextTagEdit] = [.setCasing(wordIndex: 1, casing: .allCaps)]
        let result = DictationTextTagEditApplier.apply(edits, inline: input("a b"), paragraphs: input("a\n\nc"))
        XCTAssertEqual(result.inlineText, "a b")
        XCTAssertEqual(result.paragraphsText, "a\n\nc")
    }
}
