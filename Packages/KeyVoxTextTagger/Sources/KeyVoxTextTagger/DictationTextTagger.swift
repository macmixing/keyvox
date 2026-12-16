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
        lock.lock()
        defer { lock.unlock() }
        let spans = WordSpanTokenizer(input, apostrophes: apostrophes)
        let judged = (spans.sentencePeriods().map(Judged.period)
            + spans.midSentenceCapitals(using: tokenizer).map(Judged.capital)).sorted { $0.wordIndex < $1.wordIndex }
        guard !judged.isEmpty else { return [] }
        let tokens = tokenizer.encode(input.text, words: spans.words.map(\.range))
        guard !tokens.ranges.contains(where: \.isEmpty) else { return [] }
        return weights.data.withUnsafeBytes { raw in
            let math = EncoderMath(weights: weights, bytes: raw)
            let scores = HeadScores(math: math, observe: observe)
            var activeWindow: Int?
            return judged.flatMap { item -> [DictationTextTagEdit] in
                let index = item.wordIndex
                let word = encoder.pool(tokens.ids, tokens.ranges[index], math, activeWindow: &activeWindow)
                // Every judged word follows another one.
                let prevRange = tokens.ranges[index - 1]
                let previous = encoder.pool(tokens.ids, prevRange, math, activeWindow: &activeWindow)
                switch item {
                case .period:
                    let afterRange = tokens.ranges[index]
                    let dotRange = prevRange.upperBound < afterRange.lowerBound
                        ? prevRange.upperBound..<afterRange.lowerBound
                        : (prevRange.upperBound - 1)..<prevRange.upperBound
                    let period = encoder.pool(tokens.ids, dotRange, math, activeWindow: &activeWindow)
                    return BoundaryHead.edits(
                        scores.probabilities(weights.boundary, word: word, beside: previous + period),
                        word: index, capitalized: spans.isCapitalized(index), threshold: limits.wrongPeriod
                    )
                case .capital:
                    let edit = CasingHead.edit(
                        scores.probabilities(weights.casing, word: word, beside: previous), word: index,
                        threshold: limits.strayCapital
                    )
                    return edit.map { [$0] } ?? []
                }
            }
        }
    }

    private enum Judged {
        case period(Int)
        case capital(Int)

        var wordIndex: Int {
            switch self {
            case .period(let index), .capital(let index): index
            }
        }
    }
}
