import Foundation
import KeyVoxCore
import KeyVoxLinguistics
import KeyVoxTextTagger

private struct Capture: Decodable {
    let id, split, provider, inlineText, paragraphsText, processedText: String
    let languageCode: String?
    let combinations: [[Edit]]?
    /// SeamReplay's text for each chunk join, when the engine re-decoded it.
    let chunkJoinRedecodeTexts: [String?]?
}

private struct Edit: Codable, Hashable {
    let fix: String
    let index, stop: Int
    let value: String

    init(_ edit: DictationTextTagEdit) {
        switch edit {
        case .replaceBoundary(let i, let action):
            fix = "boundary"
            index = i
            stop = i + 1
            value = action == .space ? "remove" : "replace_with_comma"
        case .setCasing(let i, let action):
            fix = "casing"
            index = i
            stop = i + 1
            switch action {
            case .lowercase: value = "lowercase"
            case .capitalized: value = "capitalized"
            case .allCaps: value = "all_caps"
            }
        }
    }
}

private struct Output: Encodable {
    let id, provider, before, after: String
    let edits: [Edit]
    let withoutEdit: [String]
}

@main
enum Replay {
    @MainActor
    static func main() async throws {
        let args = CommandLine.arguments
        guard (4...5).contains(args.count) else { throw CocoaError(.fileReadInvalidFileName) }
        let resources = URL(fileURLWithPath: args[1])
        let model = args.count >= 5 ? URL(fileURLWithPath: args[4]) : resources.appendingPathComponent("text-tagger")
        guard let tagger = DictationTextTagger.load(directory: model)
                as? DictationTextTagger else { throw CocoaError(.fileReadCorruptFile) }
        let language = DictationLanguage(rawValue: "en")
        let input = try Data(contentsOf: URL(fileURLWithPath: args[2]))
        let rows = try JSONDecoder().decode([Capture].self, from: input)
        guard rows.allSatisfy({ $0.split == "dev" }) else { throw CocoaError(.fileReadCorruptFile) }
        var results = [Output]()
        for row in rows {
            let locale = DictationLocaleContext(asrLanguageCode: row.languageCode, configuredLanguageCode: language.rawValue)
            guard let engine = DictationTranscriptionEngine(rawValue: row.provider) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            // Dictation's own tagging step: protected spans, engine, chunk joins and joined-word casing.
            let tagging = TranscriptionPostProcessor(
                linguisticAnalyzer: LinguisticAnalyzerFactory.healthRouted(
                    portableResourceDirectory: { resources }, portableLanguageCode: language.rawValue,
                    diagnosticHandler: { _ in }
                ),
                textTagger: { tagger }
            )
            guard let proposal = await tagging.textTagProposalAsync(
                inlineText: row.inlineText, paragraphsText: row.paragraphsText, dictionaryEntries: [],
                localeContext: locale, engine: engine, chunkJoinRedecodeTexts: row.chunkJoinRedecodeTexts ?? []
            ) else { throw CocoaError(.fileReadCorruptFile) }
            let (inline, paragraphs, tagged) = proposal
            let edits = tagged.filter {
                DictationTextTagEditApplier.apply([$0], inline: inline, paragraphs: paragraphs,
                    includesApostrophe: tagger.includesApostrophe).paragraphsText != paragraphs.text
            }
            func process(_ text: String) async -> String {
                // Health routing persists fallback choices. Isolate every counterfactual.
                let analyzer = LinguisticAnalyzerFactory.healthRouted(
                    portableResourceDirectory: { resources }, portableLanguageCode: language.rawValue,
                    diagnosticHandler: { _ in }
                )
                let processor = TranscriptionPostProcessor(linguisticAnalyzer: analyzer)
                return await processor.processAsync(text, dictionaryEntries: [], renderMode: .multiline,
                    listFormattingEnabled: true, forceAllCaps: false, languageCode: row.languageCode)
            }
            // Unedited rows retain the original capture byte for byte.
            let before = edits.isEmpty ? row.processedText : await process(row.paragraphsText)
            var cache = [row.paragraphsText: before]
            func render(_ group: [DictationTextTagEdit]) async -> String {
                let text = DictationTextTagEditApplier.apply(group, inline: inline, paragraphs: paragraphs,
                    includesApostrophe: tagger.includesApostrophe).paragraphsText
                if let value = cache[text] { return value }
                let value = await process(text)
                cache[text] = value
                return value
            }
            for requested in row.combinations ?? [edits.map(Edit.init)] {
                let group = edits.filter { requested.contains(Edit($0)) }
                guard group.count == requested.count else { throw CocoaError(.fileReadCorruptFile) }
                let after = await render(group)
                var withoutEdit = [String]()
                for i in group.indices {
                    var rest = group
                    rest.remove(at: i)
                    withoutEdit.append(await render(rest))
                }
                results.append(Output(id: row.id, provider: row.provider, before: before, after: after,
                                      edits: group.map(Edit.init), withoutEdit: withoutEdit))
            }
        }
        try JSONEncoder().encode(results).write(to: URL(fileURLWithPath: args[3]), options: .atomic)
    }
}
