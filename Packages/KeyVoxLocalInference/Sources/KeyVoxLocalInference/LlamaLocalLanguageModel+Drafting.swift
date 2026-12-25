import Accelerate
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

    var exactPassTokenCount: Int {
        ExactSmallBatches.maximumTokenCount
    }

    func read(_ tokens: [llama_token], startingAt position: Int32, scores: DraftedReplyScores) throws {
        _ = try languageModel.decode(
            tokens: tokens,
            startingAt: position,
            context: loadedModel.context,
            needsLogits: true,
            everyToken: scores == .everyToken
        )
    }

    func readExactly(_ tokens: [llama_token], startingAt position: Int32) throws {
        _ = try ExactSmallBatches.perform {
            try languageModel.decode(
                tokens: tokens,
                startingAt: position,
                context: loadedModel.context,
                needsLogits: false
            )
        }
    }

    func forget(from position: Int32) {
        llama_memory_seq_rm(llama_get_memory(loadedModel.context), 0, position, -1)
    }

    func choice() -> llama_token {
        llama_sampler_sample(sampler, loadedModel.context, -1)
    }

    func clearChoice(row: Int) -> llama_token? {
        guard let scores = llama_get_logits_ith(loadedModel.context, Int32(row)) else { return nil }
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
        return best - runnerUp >= Self.clearLead ? llama_token(index) : nil
    }

    func endsReply(_ token: llama_token) -> Bool {
        llama_vocab_is_eog(loadedModel.vocab, token)
    }
}
