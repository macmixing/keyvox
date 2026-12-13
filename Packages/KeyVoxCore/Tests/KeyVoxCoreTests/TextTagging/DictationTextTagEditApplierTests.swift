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
            .replaceSpan(wordRange: 0..<1, replacement: "X y"),
            .setCasing(wordIndex: 1, casing: .lowercase),
            .setCasing(wordIndex: 3, casing: .allCaps),
            .replaceSpan(wordRange: 2..<4, replacement: "Z"),
            .replaceBoundary(wordIndex: 4, replacement: .comma),
            .replaceSpan(wordRange: 4..<6, replacement: "a B c"),
            .replaceSpan(wordRange: 6..<7, replacement: "Y"),
            .replaceSpan(wordRange: 7..<9, replacement: "d E"),
            .setCasing(wordIndex: 9, casing: .allCaps)
        ]
        let result = DictationTextTagEditApplier.apply(edits, inline: inline, paragraphs: paragraphs)
        XCTAssertEqual(result.inlineText, "🧭 «X y»! b Z, a B c. Y d E SS.")
        XCTAssertEqual(result.paragraphsText, "🧭 «X y»! b Z, a B c.\n\nY d E SS.")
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

    func testAnyLockedPartOfSpanInEitherTextRejectsWholeEdit() {
        let inline = "🧭 a. b c d e"
        let paragraphs = "🧭 a.\n\nb c d e"
        let edits: [DictationTextTagEdit] = [
            .replaceSpan(wordRange: 1..<4, replacement: "X"),
            .setCasing(wordIndex: 4, casing: .allCaps)
        ]
        for lockInline in [true, false] {
            let span = ((lockInline ? inline : paragraphs) as NSString).range(of: "b c d")
            for offset in span.location..<NSMaxRange(span) {
                let lock = NSRange(location: offset, length: 1)
                let result = DictationTextTagEditApplier.apply(
                    edits,
                    inline: input(inline, locks: lockInline ? [lock] : []),
                    paragraphs: input(paragraphs, locks: lockInline ? [] : [lock])
                )
                XCTAssertEqual(result.inlineText, "🧭 a. b c d E")
                XCTAssertEqual(result.paragraphsText, "🧭 a.\n\nb c d E")
            }
        }
    }

    func testOneSidedSeparatorAndWordLocksProtectBothTexts() {
        let inline = input("a. b c d", locks: [NSRange(location: 7, length: 1)])
        let paragraphs = input("a.\n\nb\n\nc d", locks: [NSRange(location: 3, length: 1)])
        let edits: [DictationTextTagEdit] = [
            .replaceBoundary(wordIndex: 1, replacement: .space),
            .replaceSpan(wordRange: 1..<3, replacement: "X"),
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
            .replaceSpan(wordRange: 2..<3, replacement: "X"),
            .replaceSpan(wordRange: 0..<2, replacement: "X"),
            .replaceSpan(wordRange: -1..<1, replacement: "X"),
            .replaceSpan(wordRange: 0..<0, replacement: "X"),
            .replaceSpan(wordRange: 4..<6, replacement: "X"),
            .replaceSpan(wordRange: 3..<4, replacement: ""),
            .replaceSpan(wordRange: 3..<4, replacement: "X,\n\nY"),
            .setCasing(wordIndex: -1, casing: .capitalized),
            .replaceBoundary(wordIndex: .max, replacement: .space)
        ]
        let result = DictationTextTagEditApplier.apply(edits, to: source)
        XCTAssertEqual(Array(result.utf8), Array(source.text.utf8))
    }

    func testLexiconAppliesToBothSourceAndReplacement() {
        let source = input("’A b")
        let edits: [DictationTextTagEdit] = [.replaceSpan(wordRange: 0..<2, replacement: "C’")]
        let keys: Set<String> = ["'a", "c'"]
        XCTAssertEqual(DictationTextTagEditApplier.apply(edits, to: source, includesApostrophe: keys.contains), "C’")
    }

    func testDivergentWordSequencesRejectPairedMapping() {
        let edits: [DictationTextTagEdit] = [.replaceSpan(wordRange: 1..<2, replacement: "X")]
        let result = DictationTextTagEditApplier.apply(edits, inline: input("a b"), paragraphs: input("a\n\nc"))
        XCTAssertEqual(result.inlineText, "a b")
        XCTAssertEqual(result.paragraphsText, "a\n\nc")
    }
}
