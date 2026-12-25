import Foundation
@preconcurrency import llama

extension LlamaLocalLanguageModel {
    /// Reads the prompt together with a drafted reply. Also returns how long the passes over the prompt took.
    func longDraftedReply(
        promptTokens: [llama_token],
        sourceText: String,
        maximumTokenCount: Int,
        loadedModel: LlamaLoadedModel,
        cancellation: LocalInferenceCancellationToken
    ) throws -> (tokens: [llama_token], promptDuration: TimeInterval) {
        let start = Date()
        var writer = LongDraftReplyWriter(
            runtime: LlamaLongDraftReplyRuntime(languageModel: self, loadedModel: loadedModel),
            prompt: promptTokens,
            source: try tokenize(sourceText, loadedModel: loadedModel, addSpecial: false, parseSpecial: true),
            passTokenLimit: Int(llama_n_batch(loadedModel.context)),
            positionLimit: Int(llama_n_ctx(loadedModel.context)),
            maximumTokenCount: maximumTokenCount,
            checkCancellation: cancellation.checkCancellation
        )
        try writer.readPrompt()
        let promptDuration = Date().timeIntervalSince(start)
        return (try writer.writeReply(), promptDuration)
    }
}

private struct LlamaLongDraftReplyRuntime: LongDraftReplyRuntime {
    let languageModel: LlamaLocalLanguageModel
    let loadedModel: LlamaLoadedModel

    func read(_ tokens: [llama_token], startingAt position: Int32, scoredCount: Int) throws {
        _ = try languageModel.decode(
            tokens: tokens,
            startingAt: position,
            context: loadedModel.context,
            scoredTokenCount: scoredCount
        )
    }

    func forget(from position: Int32) {
        llama_memory_seq_rm(llama_get_memory(loadedModel.context), 0, position, -1)
    }

    func choice(afterTokenAt index: Int) throws -> LongDraftReplyChoice {
        guard let best = loadedModel.bestToken(row: index) else {
            throw LocalLanguageModelError.decodeFailed(code: -1)
        }
        return LongDraftReplyChoice(token: best.token, lead: best.lead)
    }

    func endsReply(_ token: llama_token) -> Bool {
        llama_vocab_is_eog(loadedModel.vocab, token)
    }

    func letters(of token: llama_token) -> String {
        languageModel.tokenText(token, vocab: loadedModel.vocab).filter { $0.isLetter || $0.isNumber }.lowercased()
    }
}
