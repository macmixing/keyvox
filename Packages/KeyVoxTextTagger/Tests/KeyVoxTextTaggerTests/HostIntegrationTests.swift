import XCTest
import KeyVoxCore
import KeyVoxLinguistics
@testable import KeyVoxTextTagger

/// The bundled model files running through the post-processor the way a dictation host loads them.
/// A test that changes a data file works on its own copy of the folder.
final class HostIntegrationTests: XCTestCase {
    private let english = DictationLocaleContext(asrLanguageCode: "en", configuredLanguageCode: "en")
    private let text = "can you hear me now i think the line is bad"

    private static var bundledModel: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // KeyVoxTextTaggerTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // KeyVoxTextTagger
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent()
            .appendingPathComponent("Tools/Models")
    }

    func testHostsLoadTheBundledFolderByItsSharedName() throws {
        XCTAssertTrue(DictationTextTagger.load(resources: Self.bundledModel) is DictationTextTagger)
        XCTAssertTrue(DictationTextTagger.load(resources: nil) is NoOpDictationTextTagger)
    }

    func testApostropheListHashMismatchFallsBackToPassThrough() async throws {
        let directory = try copiedModel()
        let list = directory.appendingPathComponent("apostrophes-en.txt")
        var bytes = try Data(contentsOf: list)
        bytes[bytes.count / 2] ^= 0xFF
        try bytes.write(to: list)

        let loaded = DictationTextTagger.load(directory: directory)
        XCTAssertTrue(loaded is NoOpDictationTextTagger)

        let processor = TranscriptionPostProcessor(linguisticAnalyzer: TextLinguistics.provider, textTagger: { loaded })
        let tagged = await processor.tagTextsAsync(
            inlineText: text, paragraphsText: text, dictionaryEntries: [], localeContext: english
        )
        XCTAssertEqual(tagged.inlineText, text)
    }

    func testOnlyUnlockedSentencePeriodsAreJudged() throws {
        let tagger = try tagger(period: 0)
        let words = DictationWordSpan.tokenize(sentences, includesApostrophe: tagger.includesApostrophe)
        let every = words.indices.filter { words[$0].boundary != nil }
        let firstBreak = (sentences as NSString).range(of: ".")

        XCTAssertEqual(every.count, 2)
        XCTAssertEqual(joins(tagger, sentences), every)
        XCTAssertEqual(joins(tagger, sentences, locked: [firstBreak]), [every[1]])
        XCTAssertEqual(joins(tagger, "Are you sure? Then go! Fine"), [])
        XCTAssertEqual(joins(try self.tagger(), sentences), [])
    }

    func testOnlyUnlockedCapitalsInsideASentenceAreJudged() throws {
        let tagger = try tagger(capital: 0)
        let text = "We met The team. Then NATO sent McDonald, and we brought Some food… But nobody ate"
        func edits(locked: [NSRange] = []) -> [DictationTextTagEdit] {
            tagger.tag(.init(text: text, localeContext: english, lockedRanges: locked))
        }
        let words = DictationWordSpan.tokenize(text)
        let stray = ["The", "Some"].map { word in
            words.firstIndex { (text as NSString).substring(with: $0.range) == word }!
        }

        XCTAssertEqual(edits(), stray.map { .setCasing(wordIndex: $0, casing: .lowercase) })
        XCTAssertEqual(edits(locked: [words[stray[0]].range]), [.setCasing(wordIndex: stray[1], casing: .lowercase)])
        XCTAssertEqual(try self.tagger().tag(.init(text: text, localeContext: english)), [])
    }

    func testTitleCasingAndCompoundsAreLeftAlone() throws {
        let tagger = try tagger(capital: 0)
        let protected = [
            "We visited College of Arts and Scientists yesterday",
            "Look at Room of the Three Windows now",
            "Vatican City is small",
            "See Figure 1 for details",
            "They cheered the All-Blacks loudly",
        ]
        for sentence in protected {
            XCTAssertEqual(tagger.tag(.init(text: sentence, localeContext: english)), [], sentence)
        }
        let allowed = "The Really large crowd agreed"
        let words = DictationWordSpan.tokenize(allowed)
        let targetIndex = words.firstIndex { (allowed as NSString).substring(with: $0.range) == "Really" }!
        XCTAssertEqual(tagger.tag(.init(text: allowed, localeContext: english)), [.setCasing(wordIndex: targetIndex, casing: .lowercase)])
    }

    func testAPeriodThatClosesAnInitialOrATitleIsNotJudged() throws {
        let tagger = try tagger(period: 0)
        XCTAssertEqual(joins(tagger, "Ask J. Doe today"), [])
        XCTAssertEqual(joins(tagger, "Ask Dr. Doe today"), [])
        XCTAssertEqual(joins(tagger, "Ask them. Doe left"), [2])
    }

    func testCapitalsAfterACommaAndFrequentWordsAfterANameAreJudged() throws {
        let tagger = try tagger(capital: 0)
        func lowered(_ text: String) -> [DictationTextTagEdit] {
            tagger.tag(.init(text: text, localeContext: english))
        }
        XCTAssertEqual(lowered("we stayed, But they left"), [.setCasing(wordIndex: 2, casing: .lowercase)])
        XCTAssertEqual(lowered("we met Paris And left"), [.setCasing(wordIndex: 3, casing: .lowercase)])
    }

    private let sentences = "I went home. Then I slept. It was late"

    /// The words whose period the tagger removes.
    private func joins(_ tagger: DictationTextTagger, _ text: String, locked: [NSRange] = []) -> [Int] {
        tagger.tag(.init(text: text, localeContext: english, lockedRanges: locked)).compactMap { edit in
            if case .replaceBoundary(let index, .space) = edit { index } else { nil }
        }
    }

    private func tagger(period: Float = 1, capital: Float = 1) throws -> DictationTextTagger {
        let directory = try copiedModel()
        let config = directory.appendingPathComponent("tagger_config.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: config)) as? [String: Any])
        json["thresholds"] = ["en": ["wrong_period": period, "stray_capital": capital]]
        try JSONSerialization.data(withJSONObject: json).write(to: config)
        return try DictationTextTagger(directory: directory)
    }

    // MARK: - Helpers

    private func copiedModel() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.copyItem(
            at: Self.bundledModel.appendingPathComponent(DictationTextTagger.directoryName),
            to: directory
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }
}
