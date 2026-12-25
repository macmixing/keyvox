import Accelerate
import Foundation
@preconcurrency import llama

extension LlamaLocalLanguageModel {
    func draftedReply(
        promptTokens: [llama_token],
        sourceText: String,
        maximumTokenCount: Int,
        loadedModel: LlamaLoadedModel,
        cancellation: LocalInferenceCancellationToken
    ) throws -> [llama_token] {
        let source = try tokenize(sourceText, loadedModel: loadedModel, addSpecial: false, parseSpecial: true)
        return try DraftedReplyWriter(
            runtime: LlamaDraftedReplyRuntime(languageModel: self, loadedModel: loadedModel),
            batchLimit: Int(llama_n_batch(loadedModel.context)),
            positionLimit: Int32(llama_n_ctx(loadedModel.context)),
            maximumTokenCount: maximumTokenCount,
            checkCancellation: cancellation.checkCancellation
        ).write(prompt: promptTokens, source: source)
    }
}

private struct LlamaDraftedReplyRuntime: DraftedReplyRuntime {
    let languageModel: LlamaLocalLanguageModel
    let loadedModel: LlamaLoadedModel

    func read(_ tokens: [llama_token], startingAt position: Int32, scoredCount: Int) throws -> [DraftedReplyChoice] {
        _ = try languageModel.decode(
            tokens: tokens, startingAt: position, context: loadedModel.context,
            needsLogits: scoredCount > 0, scoredCount: scoredCount
        )
        return (tokens.count - scoredCount..<tokens.count).map(choice)
    }

    func readExactly(_ tokens: [llama_token], startingAt position: Int32) throws -> [DraftedReplyChoice] {
        ggml_metal_set_single_row_kernels(true)
        defer { ggml_metal_set_single_row_kernels(false) }
        return try read(tokens, startingAt: position, scoredCount: tokens.count)
    }

    func forget(from position: Int32) {
        llama_memory_seq_rm(llama_get_memory(loadedModel.context), 0, position, -1)
    }

    private func choice(row: Int) -> DraftedReplyChoice {
        guard let scores = llama_get_logits_ith(loadedModel.context, Int32(row)) else { return (0, 0) }
        let count = Int(llama_vocab_n_tokens(loadedModel.vocab))
        var best: Float = 0
        var bestIndex: vDSP_Length = 0
        vDSP_maxvi(scores, 1, &best, &bestIndex, vDSP_Length(count))
        let index = Int(bestIndex)
        var runnerUp = -Float.infinity
        for others in [0..<index, (index + 1)..<count] where !others.isEmpty {
            var highest: Float = 0
            vDSP_maxv(scores + others.lowerBound, 1, &highest, vDSP_Length(others.count))
            runnerUp = max(runnerUp, highest)
        }
        return (llama_token(index), best - runnerUp)
    }

    func endsReply(_ token: llama_token) -> Bool {
        llama_vocab_is_eog(loadedModel.vocab, token)
    }

    func isWord(_ token: llama_token) -> Bool {
        languageModel.tokenText(token, vocab: loadedModel.vocab).contains { $0.isLetter || $0.isNumber }
    }
}

// Harness only: the shipped engine lacks the switch, the patched one is loaded through DYLD_FRAMEWORK_PATH.
private let setter = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "ggml_metal_set_single_row_kernels")!
private func ggml_metal_set_single_row_kernels(_ value: Bool) { unsafeBitCast(setter, to: (@convention(c) (Bool) -> Void).self)(value) }
