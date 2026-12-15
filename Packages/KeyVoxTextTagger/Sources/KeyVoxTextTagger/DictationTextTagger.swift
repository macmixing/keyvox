import Foundation
import KeyVoxCore

/// The encoder workspace and unpack buffer are exclusively held under lock.
public final class DictationTextTagger: DictationTextTagging, @unchecked Sendable {
    let weights: TensorWeightFile
    let tokenizer: SentencePieceTokenizer
    let apostrophes: EdgeApostrophes
    private let encoder: TransformerEncoder
    private let config: TextTaggerConfiguration
    let lock = NSLock()

    /// The folder each host bundles the model files in, beside its other resources.
    public static let directoryName = "text-tagger"

    /// The tagger in the bundled folder inside `resources`, or a pass-through when its files are
    /// absent or fail their pinned hashes.
    public static func load(resources: URL?) -> any DictationTextTagging {
        guard let resources else { return NoOpDictationTextTagger() }
        return load(directory: resources.appendingPathComponent(directoryName, isDirectory: true))
    }

    public static func load(directory: URL) -> any DictationTextTagging {
        do { return try Self(directory: directory) }
        catch { return NoOpDictationTextTagger() }
    }

    init(directory: URL) throws {
        let settings = try TextTaggerConfiguration.read(directory)
        config = settings
        let language = TextTaggerLanguage.english.rawValue
        let edges = directory.appendingPathComponent("apostrophes-\(language).txt")
        apostrophes = EdgeApostrophes(data: try TextTaggerConfiguration.mapped(
            edges, digest: settings.apostrophesSha256[language]))
        let pieces = directory.appendingPathComponent("tokenizer.bin")
        tokenizer = try SentencePieceTokenizer(table: TextTaggerConfiguration.mapped(
            pieces, digest: settings.tokenizerSha256))
        weights = try TensorWeightFile(data: TextTaggerConfiguration.mapped(
            directory.appendingPathComponent("tagger-v1.kvdt"), digest: settings.weightsSha256))
        encoder = TransformerEncoder(weights)
    }

    public func includesApostrophe(_ key: String) -> Bool {
        apostrophes.spellings.contains(key)
    }

    public func tag(_ input: DictationTextTaggerInput) -> [DictationTextTagEdit] {
        infer(input, observe: nil)
    }

    func infer(_ input: DictationTextTaggerInput, observe: (([Float], [Float]) -> Void)?) -> [DictationTextTagEdit] {
        guard let language = TextTaggerLanguage(input.localeContext),
              let limits = config.thresholds[language.rawValue] else { return [] }
        let joinCutoffs = input.engine.flatMap { limits.join[$0.rawValue] }
        lock.lock()
        defer { lock.unlock() }
        let spans = WordSpanTokenizer(input, apostrophes: apostrophes)
        guard !spans.words.isEmpty else { return [] }
        let tokens = tokenizer.encode(input.text, words: spans.words.map(\.range))
        guard !tokens.ranges.contains(where: \.isEmpty) else { return [] }
        return weights.data.withUnsafeBytes { raw in
            let math = EncoderMath(weights: weights, bytes: raw)
            var edits = [DictationTextTagEdit]()
            var casing = [DictationTextTagEdit]()
            var activeWindow: Int?
            let count = spans.words.count
            for first in stride(from: 0, to: count, by: weights.stride) {
                let starts = first..<min(first + weights.stride, count)
                let pooled = encoder.pool(tokens.ids, tokens.ranges[starts], math, activeWindow: &activeWindow)
                let scores = HeadScores(math: math, pooled: pooled, firstWord: first, observe: observe)
                for i in starts {
                    let word = spans.words[i]
                    if input.chunkJoinWordIndices.contains(i), let gap = word.boundary, spans.unlocked(gap) {
                        let row = scores.probabilities(scores.project(weights.boundary, i))
                        if let cutoff = joinCutoffs?.cutoff(redecodeJoins: input.chunkJoinRedecodes[i]),
                           let edit = BoundaryHead.edit(row, word: i, cutoff: cutoff) {
                            edits.append(edit)
                        }
                    }
                    if spans.eligible(i) {
                        let row = scores.probabilities(scores.project(weights.casing, i))
                        if let edit = CasingHead.edit(row, word: i, cutoff: limits.lowercase) { casing.append(edit) }
                    }
                }
            }
            return edits + casing
        }
    }
}
