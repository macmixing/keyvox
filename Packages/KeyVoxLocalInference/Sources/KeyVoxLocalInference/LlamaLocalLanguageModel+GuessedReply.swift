import Accelerate
import Foundation
@preconcurrency import llama

extension LlamaLocalLanguageModel {
    typealias ExactSmallBatchesSetter = @Sendable @convention(c) (Bool) -> Void

    /// Makes tokens that are read together score exactly as if they were read one at a time. Without it, checking
    /// guesses could change the reply. Without dotprod, tokens read together take as long as one at a time.
    static let setExactSmallBatches: ExactSmallBatchesSetter? = {
        var hasDotprod: Int32 = 0
        var size = MemoryLayout.size(ofValue: hasDotprod)
        guard sysctlbyname("hw.optional.arm.FEAT_DotProd", &hasDotprod, &size, nil, 0) == 0, hasDotprod != 0 else {
            return nil
        }
        let address = LlamaBackendFunction.address(of: "ggml_backend_cpu_set_exact_small_batches", backend: "CPU")
        return address.map { unsafeBitCast($0, to: ExactSmallBatchesSetter.self) }
    }()

    /// Expects the prompt to have been read just before, with scores for its last token.
    func guessedReply(
        sourceText: String,
        startingAt startPosition: Int32,
        maximumTokenCount: Int,
        loadedModel: LlamaLoadedModel,
        setExactSmallBatches: ExactSmallBatchesSetter,
        cancellation: LocalInferenceCancellationToken
    ) throws -> [llama_token] {
        guard let context = loadedModel.context else {
            throw LocalLanguageModelError.contextCreateFailed
        }
        let writer = GuessedReplyWriter(
            startPosition: startPosition,
            positionLimit: Int32(llama_n_ctx(context)),
            passTokenLimit: Int(llama_n_batch(context)),
            maximumTokenCount: maximumTokenCount,
            endsReply: { llama_vocab_is_eog(loadedModel.vocab, $0) },
            read: { tokens, position in
                try cancellation.checkCancellation()
                setExactSmallBatches(true)
                defer { setExactSmallBatches(false) }
                _ = try self.decode(
                    tokens: tokens,
                    startingAt: position,
                    context: context,
                    needsLogits: true,
                    everyToken: true
                )
                return try tokens.indices.map { try self.bestToken(row: Int32($0), loadedModel: loadedModel) }
            },
            forget: { llama_memory_seq_rm(llama_get_memory(context), 0, $0, -1) }
        )
        let reply = try writer.write(
            firstToken: try bestToken(row: -1, loadedModel: loadedModel),
            source: try tokenize(sourceText, loadedModel: loadedModel, addSpecial: false, parseSpecial: false)
        )
        try cancellation.checkCancellation()
        return reply
    }

    private func bestToken(row: Int32, loadedModel: LlamaLoadedModel) throws -> llama_token {
        guard let scores = llama_get_logits_ith(loadedModel.context, row) else {
            throw LocalLanguageModelError.decodeFailed(code: -1)
        }
        var highest: Float = 0
        var index: vDSP_Length = 0
        vDSP_maxvi(scores, 1, &highest, &index, vDSP_Length(llama_vocab_n_tokens(loadedModel.vocab)))
        return llama_token(index)
    }
}
