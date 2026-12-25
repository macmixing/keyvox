import Accelerate
import Foundation
@preconcurrency import llama

typealias SetSingleRowKernels = @convention(c) (Bool) -> Void
let setSingleRowKernels: SetSingleRowKernels? = ProcessInfo.processInfo.environment["NOEXACT"] != nil ? nil
    : dlsym(UnsafeMutableRawPointer(bitPattern: -2), "ggml_metal_set_single_row_kernels").map { unsafeBitCast($0, to: SetSingleRowKernels.self) }

struct LlamaDraftedReplyRuntime: DraftedReplyRuntime {
    let languageModel: LlamaLocalLanguageModel
    let loadedModel: LlamaLoadedModel

    func read(_ tokens: [llama_token], startingAt position: Int32, scoredCount: Int) throws -> [DraftedReplyChoice] {
        let began = DispatchTime.now().uptimeNanoseconds
        _ = try languageModel.decode(
            tokens: tokens, startingAt: position, context: loadedModel.context, scoredCount: scoredCount
        )
        let decoded = DispatchTime.now().uptimeNanoseconds
        llama_synchronize(loadedModel.context)
        let waited = DispatchTime.now().uptimeNanoseconds
        defer { DraftClock.note(tokens.count, decoded - began, waited - decoded, DispatchTime.now().uptimeNanoseconds - waited) }
        return (tokens.count - scoredCount..<tokens.count).map(choice)
    }

    func readExactly(_ tokens: [llama_token], startingAt position: Int32) throws -> [DraftedReplyChoice] {
        guard let setSingleRowKernels else {
            return try tokens.enumerated().flatMap { index, token in
                try read([token], startingAt: position + Int32(index), scoredCount: 1)
            }
        }
        setSingleRowKernels(true)
        defer { setSingleRowKernels(false) }
        return try read(tokens, startingAt: position, scoredCount: tokens.count)
    }

    func forget(from position: Int32) {
        llama_memory_seq_rm(llama_get_memory(loadedModel.context), 0, position, -1)
    }

    private func choice(row: Int) -> DraftedReplyChoice {
        guard let scores = llama_get_logits_ith(loadedModel.context, Int32(row)) else { return .init(token: 0, lead: 0) }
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
        return .init(token: llama_token(index), lead: best - runnerUp)
    }

    func endsReply(_ token: llama_token) -> Bool {
        llama_vocab_is_eog(loadedModel.vocab, token)
    }

    func isWord(_ token: llama_token) -> Bool {
        languageModel.tokenText(token, vocab: loadedModel.vocab).contains { $0.isLetter || $0.isNumber }
    }
}

/// Harness only.
public enum DraftClock {
    nonisolated(unsafe) public static var on = false
    nonisolated(unsafe) public static var rows: [(n: Int, call: Double, wait: Double, scan: Double)] = []
    static func note(_ n: Int, _ a: UInt64, _ b: UInt64, _ c: UInt64) { if on { rows.append((n, Double(a) / 1e6, Double(b) / 1e6, Double(c) / 1e6)) } }
}

public func tuneDrafting(widest: Int, lead: Float) { DraftedReplyWriter.widestPass = widest; DraftedReplyWriter.clearLead = lead }
public func wrongLeads() -> [Float] { DraftedReplyWriter.wrongLeads.sorted() }
