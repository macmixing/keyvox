import KeyVoxPronunciation
import XCTest
@testable import KeyVoxCore

final class DictionaryNumericMatchingTests: LinguisticAnalyzerTestCase {
    func testLeadingZeroTokenUsesCanonicalIntegerSpellingAndSource() {
        let variants = DictionaryNumericMatching.phraseVariants(for: ["001"])

        XCTAssertTrue(variants.contains { variant in
            variant.normalized == "one" && variant.numericSourceTokens == ["1"]
        })
    }

    func testNumericTokenOutsideCacheUsesFormatterSpelling() {
        XCTAssertEqual(
            DictionaryNumericTokens.tokenVariants(for: "1000"),
            ["1000", "one thousand"]
        )
    }

    func testEmbeddedNumericSegmentsExpandWithoutLosingTheirSources() {
        let variants = DictionaryNumericMatching.phraseVariants(for: ["3d2"])

        XCTAssertTrue(variants.contains { variant in
            variant.normalized == "three d two"
                && variant.numericSourceTokens == ["3", nil, "2"]
        })
    }

    func testEmbeddedLetterRunsAreNotReinterpretedAsCardinals() {
        let variants = DictionaryNumericMatching.phraseVariants(for: ["one", "3one2"])

        XCTAssertTrue(variants.contains { $0.normalized == "1 three one two" })
        XCTAssertFalse(variants.contains { $0.normalized.contains("three 1 two") })
    }
}
