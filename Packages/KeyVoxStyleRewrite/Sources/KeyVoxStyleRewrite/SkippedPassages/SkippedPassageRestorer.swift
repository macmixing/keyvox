import Foundation

/// Puts back what a rewrite skipped. Each skipped passage is rewritten once more by itself, and goes
/// back as dictated when that attempt is not usable. A complete rewrite only costs the comparison.
@MainActor
struct SkippedPassageRestorer {
    let planner: TextTransformChunkPlanner
    let responder: any TextTransformChunkResponding

    func restoringSkippedPassages(
        in rewritten: String,
        of chunk: TextTransformChunk,
        request: TextTransformRequest
    ) async -> String {
        let comparison = await SkippedPassageComparison.make(dictated: chunk.text, rewritten: rewritten)
        guard !comparison.passages.isEmpty else { return rewritten }

        let joiner = SkippedPassageJoiner(comparison: comparison)
        var replacements: [String] = []
        for passage in comparison.passages {
            let dictated = joiner.dictatedText(of: passage)
            let replacement = await secondAttempt(at: dictated, of: chunk, request: request)
            replacements.append(replacement ?? dictated)
        }
        return joiner.joined(with: replacements)
    }

    private func secondAttempt(
        at dictated: String,
        of chunk: TextTransformChunk,
        request: TextTransformRequest
    ) async -> String? {
        let passage = TextTransformChunk(
            index: chunk.index,
            text: dictated,
            separatorAfter: "",
            inputTokenCount: await planner.tokenCount(for: dictated)
        )
        guard let rewritten = try? await responder
            .transformChunk(passage, request: request)
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !rewritten.isEmpty,
            !StyleRewritePromptLeakGuard.containsPromptLeak(output: rewritten, request: request) else {
            return nil
        }

        let comparison = await SkippedPassageComparison.make(dictated: dictated, rewritten: rewritten)
        return comparison.passages.isEmpty ? rewritten : nil
    }
}
