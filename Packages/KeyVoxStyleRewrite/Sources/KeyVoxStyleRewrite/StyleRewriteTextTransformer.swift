import Foundation
import KeyVoxLinguistics

public struct StyleRewriteTextTransformTokenCounter: TextTransformTokenCounting {
    private let fallbackTokenCounter: any TextTransformTokenCounting

    public init(fallbackTokenCounter: any TextTransformTokenCounting = ApproximateTextTransformTokenCounter()) {
        self.fallbackTokenCounter = fallbackTokenCounter
    }

    public func tokenCount(for text: String) async throws -> Int {
        try await fallbackTokenCounter.tokenCount(for: text)
    }
}

@MainActor
public final class StyleRewriteTextTransformer: DictationTextTransforming {
    public typealias ChunkResponderProvider = @MainActor (TextTransformRequest) -> any TextTransformChunkResponding

    private let tokenCounter: any TextTransformTokenCounting
    private let chunkResponderProvider: ChunkResponderProvider
    private let outputRepairExecutor: OutputRepairExecutor

    public init(
        tokenCounter: any TextTransformTokenCounting = StyleRewriteTextTransformTokenCounter(),
        linguisticAnalyzer: any LinguisticAnalyzing = TextLinguistics.provider,
        chunkResponderProvider: @escaping ChunkResponderProvider
    ) {
        self.tokenCounter = tokenCounter
        outputRepairExecutor = OutputRepairExecutor(linguisticAnalyzer: linguisticAnalyzer)
        self.chunkResponderProvider = chunkResponderProvider
    }

    public func prewarm(request: TextTransformRequest) {}

    public func transform(_ request: TextTransformRequest) async -> TextTransformResult {
        let transformStart = Date()
        let modelInputText = StyleRewriteInputVariantSelection.baseText(
            for: StyleRewriteStyle(rawValue: request.styleIdentifier) ?? .none,
            baseText: request.baseText,
            deterministicVariants: request.deterministicVariants
        )
        let modelRequest = request.replacingBaseText(modelInputText)

        if request.styleIdentifier == StyleRewriteStyle.chill.styleIdentifier {
            return await transformChill(
                request,
                modelRequest: modelRequest,
                transformStart: transformStart
            )
        }

        let runner = TextTransformChunkRunner(
            planner: TextTransformChunkPlanner(tokenCounter: tokenCounter),
            responder: chunkResponderProvider(modelRequest)
        )
        let result = await runner.transform(modelRequest)

        if request.styleIdentifier == StyleRewriteStyle.casual.styleIdentifier {
            return await cleanupResult(
                request: request,
                repairOriginalText: modelRequest.baseText,
                result: result
            )
        }

        let finalText = await outputRepairExecutor.repairModelOutput(
            original: modelRequest.baseText,
            rewritten: result.finalText,
            languageCode: request.languageCode,
            wording: wording(of: result.finalText, for: request)
        )
        let repairedResult = result.withOriginalText(request.baseText).withProcessingMode(
            "local-model",
            finalText: finalText,
            applied: finalText != request.baseText && result.errors.isEmpty
        )
        return StyleRewritePromptLeakGuard.fallbackIfNeeded(
            request: request,
            result: repairedResult,
            processingMode: "local-model-prompt-leak-fallback"
        )
    }

    private func transformChill(
        _ request: TextTransformRequest,
        modelRequest: TextTransformRequest,
        transformStart: Date
    ) async -> TextTransformResult {
        let runner = TextTransformChunkRunner(
            planner: TextTransformChunkPlanner(tokenCounter: tokenCounter),
            responder: chunkResponderProvider(modelRequest)
        )
        let runnerResult = await runner.transform(modelRequest)
        let cleanupSucceeded = runnerResult.errors.isEmpty
        let punctuationRepairedCleanup: String?
        if cleanupSucceeded {
            punctuationRepairedCleanup = await outputRepairExecutor.repairModelOutput(
                original: modelRequest.baseText,
                rewritten: runnerResult.finalText,
                languageCode: request.languageCode,
                wording: wording(of: runnerResult.finalText, for: request)
            )
        } else {
            punctuationRepairedCleanup = nil
        }
        let sourceText = cleanupSucceeded
            ? punctuationRepairedCleanup ?? runnerResult.finalText
            : request.baseText
        let processingMode: String
        if !cleanupSucceeded {
            processingMode = "local-model-cleanup-failed+heuristic"
        } else {
            processingMode = "local-model-cleanup+heuristic"
        }

        let result = await chillResult(
            request: request,
            sourceText: sourceText,
            transformStart: transformStart,
            chunkCount: runnerResult.chunkCount,
            chunkTimings: runnerResult.chunkTimings,
            errors: runnerResult.errors,
            processingMode: processingMode,
            appliedOverride: cleanupSucceeded ? nil : false
        )
        return StyleRewritePromptLeakGuard.fallbackIfNeeded(
            request: request,
            result: result,
            processingMode: "local-model-prompt-leak-fallback"
        )
    }

    private func chillResult(
        request: TextTransformRequest,
        sourceText: String,
        transformStart: Date,
        chunkCount: Int? = nil,
        chunkTimings: [TextTransformChunkTiming] = [],
        errors: [TextTransformErrorSummary] = [],
        processingMode: String,
        appliedOverride: Bool? = nil
    ) async -> TextTransformResult {
        let formattedText = ChillHeuristicFormatter().format(sourceText)
        let finalText = await outputRepairExecutor.repairModelOutput(
            original: sourceText,
            rewritten: formattedText,
            languageCode: request.languageCode
        )
        return TextTransformResult(
            originalText: request.baseText,
            finalText: finalText,
            styleIdentifier: request.styleIdentifier,
            duration: Date().timeIntervalSince(transformStart),
            chunkCount: chunkCount ?? (request.baseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 1),
            applied: appliedOverride ?? (finalText != request.baseText),
            chunkTimings: chunkTimings,
            errors: errors,
            processingMode: processingMode
        )
    }

    private func cleanupResult(
        request: TextTransformRequest,
        repairOriginalText: String,
        result: TextTransformResult
    ) async -> TextTransformResult {
        log(
            "modelOutput style=\(request.styleIdentifier) base=\(debugText(repairOriginalText)) final=\(debugText(result.finalText)) errors=\(result.errors.count)"
        )
        let finalText = await outputRepairExecutor.repairModelOutput(
            original: repairOriginalText,
            rewritten: result.finalText,
            languageCode: request.languageCode,
            wording: wording(of: result.finalText, for: request)
        )
        log("repairedOutput style=\(request.styleIdentifier) final=\(debugText(finalText))")
        let processingMode = result.errors.isEmpty
            ? "local-model-cleanup"
            : "local-model-cleanup-partial"

        let repairedResult = TextTransformResult(
            originalText: request.baseText,
            finalText: finalText,
            styleIdentifier: request.styleIdentifier,
            duration: result.duration,
            chunkCount: result.chunkCount,
            applied: finalText != request.baseText && result.errors.isEmpty,
            chunkTimings: result.chunkTimings,
            errors: result.errors,
            processingMode: processingMode
        )
        return StyleRewritePromptLeakGuard.fallbackIfNeeded(
            request: request,
            result: repairedResult,
            processingMode: "local-model-prompt-leak-fallback"
        )
    }

    /// A leaked prompt was not said either, but it has to stay for the leak check that follows the repairs.
    private func wording(of modelOutput: String, for request: TextTransformRequest) -> RewriteWording? {
        guard !StyleRewritePromptLeakGuard.containsPromptLeak(output: modelOutput, request: request) else { return nil }
        return request.styleIdentifier == StyleRewriteStyle.polished.styleIdentifier ? .mayReword : .asSpoken
    }

    private func log(_ message: String) {
        #if DEBUG
        NSLog("[StyleRewriteTextTransformer] %@", message)
        #endif
    }

    private func debugText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\t", with: "\\t")
    }
}

private extension TextTransformResult {
    func withOriginalText(_ originalText: String) -> TextTransformResult {
        TextTransformResult(
            originalText: originalText,
            finalText: finalText,
            styleIdentifier: styleIdentifier,
            duration: duration,
            chunkCount: chunkCount,
            applied: applied,
            chunkTimings: chunkTimings,
            errors: errors,
            processingMode: processingMode
        )
    }

    func withProcessingMode(
        _ processingMode: String,
        finalText: String? = nil,
        applied: Bool
    ) -> TextTransformResult {
        TextTransformResult(
            originalText: originalText,
            finalText: finalText ?? self.finalText,
            styleIdentifier: styleIdentifier,
            duration: duration,
            chunkCount: chunkCount,
            applied: applied,
            chunkTimings: chunkTimings,
            errors: errors,
            processingMode: processingMode
        )
    }
}
