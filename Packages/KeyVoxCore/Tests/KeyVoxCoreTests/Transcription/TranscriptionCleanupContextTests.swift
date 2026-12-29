import Foundation
import KeyVoxLinguistics
import XCTest
@testable import KeyVoxCore

final class TranscriptionCleanupContextTests: LinguisticAnalyzerTestCase {
    func testRunsOfOneDictationMatchSeparateRuns() async {
        let shared = TranscriptionPostProcessor()
        let paragraphs = "project notes one cue board two cue board\n\nthe cafe\u{301} opens at five thirty pm"
        let inline = "project notes one cue board two cue board the café opens at five thirty pm"
        let entries = [DictionaryEntry(phrase: "Cueboard")]
        let context = TranscriptionCleanupContext(dictionaryEntries: entries, languageCode: "en")

        for text in [paragraphs, inline, inline.decomposedStringWithCanonicalMapping] {
            for renderMode in [ListRenderMode.multiline, .singleLineInline] {
                for listsEnabled in [true, false] {
                    for forceAllCaps in [false, true] {
                        let separate = TranscriptionPostProcessor().process(
                            text,
                            dictionaryEntries: entries,
                            renderMode: renderMode,
                            listFormattingEnabled: listsEnabled,
                            forceAllCaps: forceAllCaps,
                            languageCode: "en"
                        )
                        let reused = await shared.processAsync(
                            text,
                            renderMode: renderMode,
                            listFormattingEnabled: listsEnabled,
                            forceAllCaps: forceAllCaps,
                            context: context
                        )
                        XCTAssertTrue(reused.utf8.elementsEqual(separate.utf8))
                    }
                }
            }
        }
    }

    func testRepeatedRunOfOneDictationDoesNotAnalyzeAgain() async {
        let analyzer = CountingLinguisticAnalyzer(base: TextLinguistics.provider)
        let processor = TranscriptionPostProcessor(linguisticAnalyzer: analyzer)
        let context = TranscriptionCleanupContext(dictionaryEntries: [], languageCode: "en")
        let text = "we should meet again tomorrow"

        let first = await processor.processAsync(
            text, renderMode: .multiline, listFormattingEnabled: true, context: context
        )
        let callsAfterFirst = analyzer.callCount
        let second = await processor.processAsync(
            text, renderMode: .singleLineInline, listFormattingEnabled: false, context: context
        )

        XCTAssertGreaterThan(callsAfterFirst, 0)
        XCTAssertEqual(analyzer.callCount, callsAfterFirst)
        XCTAssertEqual(second, first)
    }

    func testOverlappingDictationsKeepTheirOwnDictionary() async {
        let processor = TranscriptionPostProcessor()
        let text = "one cue board two cue board"
        let withEntry = TranscriptionCleanupContext(
            dictionaryEntries: [DictionaryEntry(phrase: "Cueboard")],
            languageCode: "en"
        )
        let withoutEntry = TranscriptionCleanupContext(dictionaryEntries: [], languageCode: "en")

        func run(_ context: TranscriptionCleanupContext, listsEnabled: Bool) async -> String {
            await processor.processAsync(
                text, renderMode: .multiline, listFormattingEnabled: listsEnabled, context: context
            )
        }

        for listsEnabled in [true, false] {
            let corrected = await run(withEntry, listsEnabled: listsEnabled)
            let uncorrected = await run(withoutEntry, listsEnabled: listsEnabled)
            XCTAssertTrue(corrected.contains("Cueboard"))
            XCTAssertFalse(uncorrected.contains("Cueboard"))
        }
    }
}

private final class CountingLinguisticAnalyzer: LinguisticAnalyzing, @unchecked Sendable {
    private let base: any LinguisticAnalyzing
    private let lock = NSLock()
    private var calls = 0

    init(base: any LinguisticAnalyzing) { self.base = base }
    var callCount: Int { lock.withLock { calls } }

    func analyze(
        _ text: String,
        range: NSRange?,
        languageCode: String?,
        features: LinguisticFeatures,
        grouping: LinguisticGrouping
    ) -> LinguisticAnalysis {
        lock.withLock { calls += 1 }
        return base.analyze(text, range: range, languageCode: languageCode, features: features, grouping: grouping)
    }
}
