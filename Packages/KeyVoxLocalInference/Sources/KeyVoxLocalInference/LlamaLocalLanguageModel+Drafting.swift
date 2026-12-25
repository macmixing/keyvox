import Foundation
@preconcurrency import llama

extension LlamaLocalLanguageModel {
    func draftedReply(
        sourceText: String,
        maximumTokenCount: Int,
        startingAt startPosition: Int32,
        sampler: UnsafeMutablePointer<llama_sampler>,
        loadedModel: LlamaLoadedModel,
        cancellation: LocalInferenceCancellationToken
    ) throws -> [llama_token] {
        let source = try tokenize(sourceText, loadedModel: loadedModel, addSpecial: false, parseSpecial: true)
        return try DraftedReplyWriter(
            runtime: LlamaDraftedReplyRuntime(languageModel: self, loadedModel: loadedModel, sampler: sampler),
            startPosition: startPosition,
            positionLimit: Int32(llama_n_ctx(loadedModel.context)),
            maximumTokenCount: maximumTokenCount,
            checkCancellation: cancellation.checkCancellation
        ).write(source: source)
    }
}

private struct LlamaDraftedReplyRuntime: DraftedReplyRuntime {
    /// How far the best score has to lead before a pass over several tokens may settle the choice.
    private static let clearLead: Float = 0.1

    let languageModel: LlamaLocalLanguageModel
    let loadedModel: LlamaLoadedModel
    let sampler: UnsafeMutablePointer<llama_sampler>

    func read(_ tokens: [llama_token], startingAt position: Int32, scores: DraftedReplyScores) throws {
        let scoredTokenCount = switch scores {
        case .none: 0
        case .lastToken: 1
        case .everyToken: tokens.count
        }
        _ = try languageModel.decode(
            tokens: tokens,
            startingAt: position,
            context: loadedModel.context,
            scoredTokenCount: scoredTokenCount
        )
    }

    func forget(from position: Int32) {
        llama_memory_seq_rm(llama_get_memory(loadedModel.context), 0, position, -1)
    }

    func choice() -> llama_token {
        llama_sampler_sample(sampler, loadedModel.context, -1)
    }

    func clearChoice(row: Int) -> llama_token? {
        guard let best = loadedModel.bestToken(row: row) else { return nil }
        return best.lead >= Self.clearLead ? best.token : nil
    }

    func endsReply(_ token: llama_token) -> Bool {
        llama_vocab_is_eog(loadedModel.vocab, token)
    }
}
