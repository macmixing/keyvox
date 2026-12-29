import Accelerate
import Foundation
import os
@preconcurrency import llama

extension LlamaLocalLanguageModel {
    /// The outcome of `DraftingCheck`, which holds for as long as the app runs. Nil until the check has run.
    private static let draftingCheckOutcome = OSAllocatedUnfairLock<Bool?>(initialState: nil)

    static var passedDraftingCheck: Bool {
        draftingCheckOutcome.withLock { $0 } ?? false
    }

    /// The limits of drafting were measured with every layer on an Apple GPU.
    static func canDraft(configuration: LocalLanguageModelConfiguration, gpuLayerCount: Int32) -> Bool {
        #if os(macOS) && arch(arm64)
        return gpuLayerCount < 0 && configuration.batchTokenCount >= DraftingCheck.tokenCount
        #else
        return false
        #endif
    }

    /// Runs the check while a model is prepared, ahead of a reply, so that no reply is slower for it.
    func runDraftingCheckIfNeeded(_ loadedModel: LlamaLoadedModel) {
        guard loadedModel.canDraft, let context = loadedModel.context, SingleTokenKernels.isAvailable,
              Self.draftingCheckOutcome.withLock({ $0 }) == nil else { return }
        let start = Date()
        let check = DraftingCheck(
            runtime: LlamaDraftedReplyRuntime(languageModel: self, loadedModel: loadedModel, context: context),
            vocabularyCount: Int(llama_vocab_n_tokens(loadedModel.vocab))
        )
        guard let outcome = try? check.passes() else { return }
        Self.draftingCheckOutcome.withLock { $0 = outcome }
        diagnosticLog("drafting check passed=\(outcome) duration=\(Date().timeIntervalSince(start))")
    }

    func draftedReply(
        promptTokens: [llama_token],
        sourceText: String,
        maximumTokenCount: Int,
        loadedModel: LlamaLoadedModel,
        context: OpaquePointer,
        cancellation: LocalInferenceCancellationToken
    ) throws -> [llama_token] {
        let source = try tokenize(sourceText, loadedModel: loadedModel, addSpecial: false, parseSpecial: true)
        return try DraftedReplyWriter(
            runtime: LlamaDraftedReplyRuntime(languageModel: self, loadedModel: loadedModel, context: context),
            batchLimit: Int(llama_n_batch(context)),
            positionLimit: Int32(llama_n_ctx(context)),
            maximumTokenCount: maximumTokenCount,
            checkCancellation: cancellation.checkCancellation
        ).write(prompt: promptTokens, source: source)
    }
}

private struct LlamaDraftedReplyRuntime: DraftedReplyRuntime {
    let languageModel: LlamaLocalLanguageModel
    let loadedModel: LlamaLoadedModel
    let context: OpaquePointer

    func read(_ tokens: [llama_token], startingAt position: Int32, scoredCount: Int) throws -> [DraftedReplyChoice] {
        _ = try languageModel.decode(
            tokens: tokens,
            startingAt: position,
            context: context,
            scoredCount: scoredCount
        )
        return try (tokens.count - scoredCount..<tokens.count).map(choice)
    }

    func exactPassLimit(at position: Int32) -> Int {
        SingleTokenKernels.passLimit(at: position)
    }

    func readExactly(_ tokens: [llama_token], startingAt position: Int32) throws -> [DraftedReplyChoice] {
        try SingleTokenKernels.perform {
            try read(tokens, startingAt: position, scoredCount: tokens.count)
        }
    }

    func forget(from position: Int32) {
        llama_memory_seq_rm(llama_get_memory(context), 0, position, -1)
    }

    func endsReply(_ token: llama_token) -> Bool {
        llama_vocab_is_eog(loadedModel.vocab, token)
    }

    func isWord(_ token: llama_token) -> Bool {
        languageModel.tokenText(token, vocab: loadedModel.vocab).contains { $0.isLetter || $0.isNumber }
    }

    private func choice(row: Int) throws -> DraftedReplyChoice {
        guard let scores = llama_get_logits_ith(context, Int32(row)) else {
            throw LocalLanguageModelError.decodeFailed(code: -1)
        }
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
        return DraftedReplyChoice(token: llama_token(index), lead: best - runnerUp)
    }
}
