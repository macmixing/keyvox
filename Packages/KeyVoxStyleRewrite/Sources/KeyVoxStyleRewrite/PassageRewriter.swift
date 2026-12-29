import Foundation

/// Rewrites a part of a chunk by itself, in the same style.
@MainActor
struct PassageRewriter {
    let planner: TextTransformChunkPlanner
    let responder: any TextTransformChunkResponding

    /// Nothing when the attempt has no usable text.
    func rewrite(_ passage: String, of chunk: TextTransformChunk, request: TextTransformRequest) async -> String? {
        let part = TextTransformChunk(
            index: chunk.index,
            text: passage,
            separatorAfter: "",
            inputTokenCount: await planner.tokenCount(for: passage)
        )
        guard let rewritten = try? await responder
            .transformChunk(part, request: request)
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !rewritten.isEmpty,
            !StyleRewritePromptLeakGuard.containsPromptLeak(output: rewritten, request: request) else {
            return nil
        }
        return rewritten
    }
}
