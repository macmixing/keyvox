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
        let wholeHours = WholeHourTimes(dictated: modelInputText)
        let modelRequest = request.replacingBaseText(wholeHours.shortened)

        if request.styleIdentifier == StyleRewriteStyle.chill.styleIdentifier {
            return await transformChill(
                request,
                modelRequest: modelRequest,
                wholeHours: wholeHours,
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
                modelRequest: modelRequest,
                wholeHours: wholeHours,
                result: result
            )
        }

        let finalText = await repairedText(result.finalText, modelRequest: modelRequest, wholeHours: wholeHours)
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
        wholeHours: WholeHourTimes,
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
            punctuationRepairedCleanup = await repairedText(
                runnerResult.finalText,
                modelRequest: modelRequest,
                wholeHours: wholeHours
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
        let formatter = ChillHeuristicFormatter()
        let formattedText = formatter.format(sourceText)
        let finalText = await outputRepairExecutor.repairDictionaryWords(
            DictionaryWordRepair(entries: request.dictionaryEntries) { formatter.formatDictionaryEntry($0) },
            original: sourceText,
            rewritten: outputRepairExecutor.repairModelOutput(
                original: sourceText,
                rewritten: formattedText,
                languageCode: request.languageCode
            ),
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
        modelRequest: TextTransformRequest,
        wholeHours: WholeHourTimes,
        result: TextTransformResult
    ) async -> TextTransformResult {
        log(
            "modelOutput style=\(request.styleIdentifier) base=\(debugText(modelRequest.baseText)) final=\(debugText(result.finalText)) errors=\(result.errors.count)"
        )
        let finalText = await repairedText(result.finalText, modelRequest: modelRequest, wholeHours: wholeHours)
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

    /// The dictionary comes last, so no other repair can change an entry afterwards.
    private func repairedText(
        _ rewritten: String,
        modelRequest: TextTransformRequest,
        wholeHours: WholeHourTimes
    ) async -> String {
        let repaired = wholeHours.restored(in: await outputRepairExecutor.repairModelOutput(
            original: modelRequest.baseText,
            rewritten: rewritten,
            languageCode: modelRequest.languageCode
        ))
        return await outputRepairExecutor.repairDictionaryWords(
            DictionaryWordRepair(entries: modelRequest.dictionaryEntries),
            original: modelRequest.baseText,
            rewritten: repaired,
            languageCode: modelRequest.languageCode
        )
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
