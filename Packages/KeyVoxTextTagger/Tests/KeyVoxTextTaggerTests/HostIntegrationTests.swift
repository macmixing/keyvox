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

    func testSentenceBreaksJoinOnlyWhereChunksMetForAnEngineWithACutoff() throws {
        let directory = try copiedModel()
        let config = directory.appendingPathComponent("tagger_config.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: config)) as? [String: Any])
        json["thresholds"] = ["en": ["join": [DictationTranscriptionEngine.whisper.rawValue: 0], "lowercase": 1]]
        try JSONSerialization.data(withJSONObject: json).write(to: config)
        let tagger = try DictationTextTagger(directory: directory)
        let sentences = "I went home. Then I slept. It was late"
        let breaks = DictationTextTaggerInput.joiningEveryBreak(
            sentences, localeContext: english,
            includesApostrophe: tagger.includesApostrophe
        ).chunkJoinWordIndices
        let seam = try XCTUnwrap(breaks.first)
        XCTAssertEqual(breaks.count, 2)

        func edits(_ engine: DictationTranscriptionEngine?, _ joins: IndexSet) -> [DictationTextTagEdit] {
            tagger.tag(DictationTextTaggerInput(text: sentences, localeContext: english, engine: engine, chunkJoinWordIndices: joins))
        }
        XCTAssertEqual(edits(.whisper, IndexSet(integer: seam)), [.replaceBoundary(wordIndex: seam, replacement: .space)])
        XCTAssertEqual(edits(.whisper, breaks).count, 2)
        XCTAssertEqual(edits(.whisper, []), [])
        XCTAssertEqual(edits(.parakeet, breaks), [])
        XCTAssertEqual(edits(nil, breaks), [])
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
