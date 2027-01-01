import XCTest
@testable import KeyVoxStyleRewrite

@MainActor
final class DictionaryWordTransformTests: LinguisticAnalyzerTestCase {
    private func transformed(_ dictated: String, as style: StyleRewriteStyle, model: String, entries: [String]) async -> String? {
        let transformer = StyleRewriteTextTransformer { _ in StyleRewriteTestRecordingResponder { _ in model } }
        guard let request = StyleRewriteDictationConfiguration.request(for: style, baseText: dictated, dictionaryEntries: entries) else {
            return nil
        }
        return await transformer.transform(request).finalText
    }

    func testEveryStyleKeepsAnEntryThroughTheModelAndTheCleanup() async {
        let dictated = "um put Ninety Small Boats in plotr.app and tell Oda's team"
        let model = "Put Ninety Small Boats in Plotr.app and tell oda's team."
        let entries = ["Ninety Small Boats", "plotr.app", "Oda"]

        for style in [StyleRewriteStyle.casual, .polished] {
            let text = await transformed(dictated, as: style, model: model, entries: entries)
            XCTAssertEqual(text, "Put Ninety Small Boats in plotr.app and tell Oda's team.")
        }
        let chill = await transformed(dictated, as: .chill, model: model, entries: entries)
        XCTAssertEqual(chill, "put ninety small boats in plotr.app and tell odas team")
    }

    func testChillKeepsTheSignsOfAnEntry() async {
        let text = await transformed(
            "Brew&Co has the Lumo-X",
            as: .chill,
            model: "Brew&Co has the Lumo-X.",
            entries: ["Brew&Co", "Lumo-X"]
        )
        XCTAssertEqual(text, "brew&co has the lumo-x")
    }
}
