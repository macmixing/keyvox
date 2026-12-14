import Foundation
import KeyVoxCore

/// The encoder workspace and unpack buffer are exclusively held under lock.
public final class DictationTextTagger: DictationTextTagging, @unchecked Sendable {
    let weights: TensorWeightFile
    let tokenizer: SentencePieceTokenizer
    let resolver: SoundAlikeCandidateResolver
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
        let table = directory.appendingPathComponent("sound-alike-groups-\(language).kvs")
        resolver = try SoundAlikeCandidateResolver(data: TextTaggerConfiguration.mapped(
            table, digest: settings.soundAlikeSha256[language]))
        let pieces = directory.appendingPathComponent("tokenizer.bin")
        tokenizer = try SentencePieceTokenizer(table: TextTaggerConfiguration.mapped(
            pieces, digest: settings.tokenizerSha256))
        weights = try TensorWeightFile(data: TextTaggerConfiguration.mapped(
            directory.appendingPathComponent("tagger-v1.kvdt"), digest: settings.weightsSha256))
        encoder = TransformerEncoder(weights)
    }

    public func includesApostrophe(_ key: String) -> Bool {
        resolver.apostrophes.contains(key)
    }

    public func tag(_ input: DictationTextTaggerInput) -> [DictationTextTagEdit] {
        infer(input, observe: nil)
    }

    func infer(_ input: DictationTextTaggerInput, observe: (([Float], [Float]) -> Void)?) -> [DictationTextTagEdit] {
        guard let language = TextTaggerLanguage(input.localeContext),
              let limits = config.thresholds[language.rawValue] else { return [] }
        lock.lock()
        defer { lock.unlock() }
        let spans = WordSpanTokenizer(input, resolver: resolver)
        guard !spans.words.isEmpty else { return [] }
        let tokens = tokenizer.encode(input.text, words: spans.words.map(\.range))
        guard !tokens.ranges.contains(where: \.isEmpty) else { return [] }
        return weights.data.withUnsafeBytes { raw in
            let math = EncoderMath(weights: weights, bytes: raw)
            var edits = [DictationTextTagEdit]()
            var casing = [(Int, DictationTextTagEdit)]()
            var proposals = [SoundAlikeHead.Proposal]()
            var activeWindow: Int?
            let count = spans.words.count
            for first in stride(from: 0, to: count, by: weights.stride) {
                let starts = first..<min(first + weights.stride, count)
                let search = CandidateSearch(resolver: resolver, input: spans, starts: starts)
                // Score each start once. Include enough following words for the
                // longest candidate and resolve overlaps globally after all batches.
                let end = min(count, starts.upperBound + resolver.index.maxWords - 1)
                let pooled = encoder.pool(tokens.ids, tokens.ranges[first..<end], math, activeWindow: &activeWindow)
                let scores = HeadScores(math: math, pooled: pooled, firstWord: first, observe: observe)
                for i in starts {
                    let word = spans.words[i]
                    if let gap = word.boundary, spans.unlocked(gap) {
                        let row = scores.probabilities(scores.project(weights.boundary, i..<(i+1)))
                        if let edit = BoundaryHead.edit(row, word: i, thresholds: limits) { edits.append(edit) }
                    }
                    if spans.eligible(i) {
                        let row = scores.probabilities(scores.project(weights.casing, i..<(i+1)))
                        if let edit = CasingHead.edit(row, word: i, threshold: limits.casing) { casing.append((i, edit)) }
                    }
                }
                let sound = SoundAlikeHead(scores: scores, tokenizer: tokenizer)
                search.visit { range, heard, candidates in
                    if let item = sound.proposal(range, heard: heard, choices: candidates, threshold: limits.soundAlike) {
                        proposals.append(item)
                    }
                }
            }
            let winners = SoundAlikeHead.resolve(proposals)
            var replaced = IndexSet()
            for item in winners {
                replaced.insert(integersIn: item.range)
                edits.append(.replaceSpan(wordRange: item.range, replacement: item.replacement))
            }
            for (index, edit) in casing where !replaced.contains(index) { edits.append(edit) }
            return edits
        }
    }
}
