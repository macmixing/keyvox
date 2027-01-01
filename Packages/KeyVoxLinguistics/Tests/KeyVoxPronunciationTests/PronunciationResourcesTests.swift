import XCTest
@testable import KeyVoxPronunciation

final class PronunciationResourcesTests: XCTestCase {
    func testBundledEntriesReachTheSharedLexicon() throws {
        let lexicon = PronunciationLexicon.shared
        let entry = try firstEntry(named: "lexicon-v1", extension: "tsv")
        let fields = entry.split(separator: "\t", maxSplits: 1)
        let word = DictionaryTextNormalization.normalizedToken(String(try XCTUnwrap(fields.first)))
        let signature = String(try XCTUnwrap(fields.dropFirst().first))
        XCTAssertEqual(lexicon.pronunciation(for: word), signature)
        XCTAssertEqual(lexicon.pronunciationLookup.pronunciation(for: word), signature)

        let common = try firstEntry(named: "common-words-v1", extension: "txt")
        XCTAssertTrue(lexicon.isCommonWord(DictionaryTextNormalization.normalizedToken(common)))
    }

    func testBundledWordsWithoutAPronunciationAreListed() throws {
        let lexicon = PronunciationLexicon.shared
        for word in try sampleEntries(named: "other-words-v1") {
            XCTAssertNil(lexicon.pronunciation(for: word))
            XCTAssertTrue(lexicon.isListedWord(word))
            XCTAssertFalse(lexicon.isListedWord(word + "qx"))
        }
    }

    func testBundledEverydayWordsAreWellKnown() throws {
        let lexicon = PronunciationLexicon.shared
        for word in try sampleEntries(named: "known-words-v1") + sampleEntries(named: "common-words-v1") {
            XCTAssertTrue(lexicon.isWellKnownWord(word))
            XCTAssertFalse(lexicon.isWellKnownWord(word + "qx"))
        }
    }

    func testBundledCommonWordsHoldTheWordsSentencesAreBuiltFrom() {
        let words = ["the", "and", "you", "they", "have", "was", "with", "from", "this", "what", "when", "because"]
        XCTAssertEqual(words.filter { !PronunciationLexicon.shared.isCommonWord($0) }, [])
    }

    func testBundledNoticesAndProvenanceAreReadable() throws {
        XCTAssertFalse(try XCTUnwrap(KeyVoxPronunciationResources.licensesText).isEmpty)
        XCTAssertFalse(try XCTUnwrap(KeyVoxPronunciationResources.sourcesLockText).isEmpty)
    }

    private func sampleEntries(named name: String) throws -> [String] {
        let url = try XCTUnwrap(KeyVoxPronunciationResources.url(named: name, extension: "txt"))
        let words = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
        return [words[0], words[words.count / 2], words[words.count - 1]]
    }

    private func firstEntry(named name: String, extension ext: String) throws -> String {
        let url = try XCTUnwrap(KeyVoxPronunciationResources.url(named: name, extension: ext))
        let data = try String(contentsOf: url, encoding: .utf8)
        return String(try XCTUnwrap(data.split(maxSplits: 1, whereSeparator: \.isNewline).first))
    }
}
