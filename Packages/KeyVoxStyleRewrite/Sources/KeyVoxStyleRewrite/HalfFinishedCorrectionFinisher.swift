import Foundation

/// Rewrites a correction once more that the model carried out but also left standing, which would otherwise read as if
/// the same number was said twice. Any other rewrite only costs the comparison.
@MainActor
struct HalfFinishedCorrectionFinisher {
    let passageRewriter: PassageRewriter

    func finishingCorrections(
        in rewritten: String,
        of chunk: TextTransformChunk,
        request: TextTransformRequest
    ) async -> String {
        var finished = rewritten
        for correction in await SpokenCorrections.halfFinished(original: chunk.text, rewritten: rewritten).reversed() {
            guard let replacement = await passageRewriter.rewrite(correction.joinedSentences, of: chunk, request: request),
                  await correction.isFinished(by: replacement) else {
                continue
            }
            finished.replaceSubrange(correction.rewritten, with: replacement)
        }
        return finished
    }
}
