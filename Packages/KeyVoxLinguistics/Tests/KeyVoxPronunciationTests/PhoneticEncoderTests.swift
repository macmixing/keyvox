import Foundation
import XCTest
@testable import KeyVoxPronunciation

final class PhoneticEncoderTests: XCTestCase {
    private func makeLexicon(_ pronunciations: [String: String] = [:]) -> PronunciationLexicon {
        PronunciationLexicon(
            pronunciationLookup: PronunciationLookup(pronunciationsByWord: pronunciations),
            commonWords: []
        )
    }

    func testUsesLexiconSignatureWhenAvailable() {
        let lexicon = makeLexicon(["cueboard": "KBRD"])
        let encoder = PhoneticEncoder()

        let signature = encoder.signature(for: "cueboard", lexicon: lexicon)
        XCTAssertTrue(signature == "KBRD")
    }

    func testFallbackSignatureIsDeterministic() {
        let lexicon = makeLexicon()
        let encoder = PhoneticEncoder()

        let one = encoder.signature(for: "esposito", lexicon: lexicon)
        let two = encoder.signature(for: "esposito", lexicon: lexicon)

        XCTAssertTrue(!one.isEmpty)
        XCTAssertTrue(one == two)
    }

    func testPhraseSignatureJoinsTokenSignatures() {
        let lexicon = makeLexicon(["migo": "MGO", "platform": "PLTRM"])
        let encoder = PhoneticEncoder()

        let signature = encoder.phraseSignature(for: ["migo", "platform"], lexicon: lexicon)
        XCTAssertTrue(signature == "MGO PLTRM")
    }

    func testNumericAndOrdinalTokensUseCardinalPronunciation() {
        let lexicon = makeLexicon(["eleven": "IH-L-EH-V-AH-N"])
        let encoder = PhoneticEncoder()

        XCTAssertEqual(encoder.signature(for: "11", lexicon: lexicon), "IH-L-EH-V-AH-N")
        XCTAssertEqual(encoder.signature(for: "11th", lexicon: lexicon), "IH-L-EH-V-AH-N")
    }
}
