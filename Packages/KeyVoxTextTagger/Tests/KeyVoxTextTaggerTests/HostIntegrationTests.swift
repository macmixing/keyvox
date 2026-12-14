import XCTest
import KeyVoxCore
import KeyVoxLinguistics
@testable import KeyVoxTextTagger

/// The bundled model files running through the post-processor the way a dictation host loads them.
/// Each test copies the folder so it can change only the configuration thresholds or one data file.
final class HostIntegrationTests: XCTestCase {
    private let english = DictationLocaleContext(asrLanguageCode: "en", configuredLanguageCode: "en")
    private let sentences = [
        "He said he would except the offer next week.",
        "Can you here me now? I think the line is bad.",
        "The whether is nice today so we can go outside.",
        "Your going to love this new phone.",
    ]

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

    func testSoundAlikeEditsComeOnlyFromTheConfiguredThreshold() throws {
        let closed = try tagger(soundAlike: 1)
        let open = try tagger(soundAlike: 0)

        let closedSpans = sentences.flatMap { spans(closed.tag(input($0))) }
        let openSpans = sentences.flatMap { spans(open.tag(input($0))) }

        XCTAssertTrue(closedSpans.isEmpty)
        XCTAssertFalse(openSpans.isEmpty)
    }

    func testSoundAlikeEditsApplyIdenticallyToBothRenderingsThroughThePostProcessor() async throws {
        let tagger = try tagger(soundAlike: 0)
        let inline = sentences.joined(separator: " ")
        let paragraphs = sentences.joined(separator: "\n\n")
        let edits = tagger.tag(input(inline))
        XCTAssertFalse(spans(edits).isEmpty)
        let processor = TranscriptionPostProcessor(linguisticAnalyzer: TextLinguistics.provider, textTagger: { tagger })

        let tagged = await processor.tagTextsAsync(
            inlineText: inline, paragraphsText: paragraphs, dictionaryEntries: [], localeContext: english
        )

        XCTAssertEqual(tagged.inlineText, DictationTextTagEditApplier.apply(
            edits, to: input(inline), includesApostrophe: tagger.includesApostrophe
        ))
        XCTAssertNotEqual(tagged.inlineText, inline)
        // Kept seams are the only difference left between the two renderings.
        XCTAssertEqual(tagged.paragraphsText.replacingOccurrences(of: "\n\n", with: " "), tagged.inlineText)
    }

    func testUserDictionaryWordsAreNeverReplacedBySoundAlikes() async throws {
        let tagger = try tagger(soundAlike: 0)
        let processor = TranscriptionPostProcessor(linguisticAnalyzer: TextLinguistics.provider, textTagger: { tagger })
        for sentence in sentences {
            let edits = tagger.tag(input(sentence))
            let source = sentence as NSString
            let heard = DictationWordSpan.tokenize(sentence, includesApostrophe: tagger.includesApostrophe)
            for case .replaceSpan(let range, _) in edits {
                let phrase = source.substring(with: NSRange(
                    heard[range.lowerBound].range.location..<NSMaxRange(heard[range.upperBound - 1].range)
                ))
                let tagged = await processor.tagTextsAsync(
                    inlineText: sentence, paragraphsText: sentence,
                    dictionaryEntries: [DictionaryEntry(phrase: phrase)], localeContext: english
                )
                XCTAssertTrue(tagged.inlineText.contains(phrase), phrase)
            }
        }
    }

    func testSoundAlikeTableHashMismatchFallsBackToPassThrough() async throws {
        let directory = try copiedModel()
        let table = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .first { $0.pathExtension == "kvs" })
        var bytes = try Data(contentsOf: table)
        bytes[bytes.count / 2] ^= 0xFF
        try bytes.write(to: table)

        let loaded = DictationTextTagger.load(directory: directory)
        XCTAssertTrue(loaded is NoOpDictationTextTagger)

        let processor = TranscriptionPostProcessor(linguisticAnalyzer: TextLinguistics.provider, textTagger: { loaded })
        let text = sentences.joined(separator: " ")
        let tagged = await processor.tagTextsAsync(
            inlineText: text, paragraphsText: text, dictionaryEntries: [], localeContext: english
        )
        XCTAssertEqual(tagged.inlineText, text)
    }

    // MARK: - Helpers

    private func input(_ text: String) -> DictationTextTaggerInput {
        DictationTextTaggerInput(text: text, localeContext: english)
    }

    private func spans(_ edits: [DictationTextTagEdit]) -> [Range<Int>] {
        edits.compactMap { if case .replaceSpan(let range, _) = $0 { range } else { nil } }
    }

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

    /// The bundled model with only its sound-alike threshold changed.
    private func tagger(soundAlike threshold: Double) throws -> DictationTextTagger {
        let directory = try copiedModel()
        let url = directory.appendingPathComponent("tagger_config.json")
        var config = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var thresholds = try XCTUnwrap(config["thresholds"] as? [String: [String: Double]])
        thresholds["en"]?["sound_alike"] = threshold
        config["thresholds"] = thresholds
        try JSONSerialization.data(withJSONObject: config).write(to: url)
        return try XCTUnwrap(DictationTextTagger.load(directory: directory) as? DictationTextTagger)
    }
}
