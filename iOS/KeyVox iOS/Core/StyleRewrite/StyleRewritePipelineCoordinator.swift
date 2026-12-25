import Foundation
import KeyVoxCore
import KeyVoxStyleRewrite

@MainActor
final class StyleRewritePipelineCoordinator {
    private let selectedStyleProvider: () -> StyleRewriteStyle
    private let artifactStore: StyleRewriteLatestArtifactStore
    private let textTransformer: any DictationTextTransforming
    private let releaseResources: @MainActor (String) async -> Void
    private let expectedRestyleTimeLimit: Duration
    private var isModelHeldForDictation = false
    private var activeRestyleCount = 0
    /// Set while the model is loaded for a restyle the keyboard has yet to ask for; releases the
    /// model when none comes.
    private var expectedRestyleTimeout: Task<Void, Never>?

    init(
        selectedStyleProvider: @escaping () -> StyleRewriteStyle,
        artifactStore: StyleRewriteLatestArtifactStore,
        textTransformer: any DictationTextTransforming,
        releaseResources: @escaping @MainActor (String) async -> Void = { _ in },
        expectedRestyleTimeLimit: Duration = .seconds(1)
    ) {
        self.selectedStyleProvider = selectedStyleProvider
        self.artifactStore = artifactStore
        self.textTransformer = textTransformer
        self.releaseResources = releaseResources
        self.expectedRestyleTimeLimit = expectedRestyleTimeLimit
    }

    func prewarmForUpcomingDictationIfNeeded() {
        let style = selectedStyleProvider()
        guard style.usesModelRewrite else {
            log("prewarm skipped reason=style style=\(style.styleIdentifier)")
            return
        }

        guard let request = transformRequest(for: "", languageCode: nil, deterministicVariants: []) else {
            log("prewarm skipped reason=no-request style=\(style.styleIdentifier)")
            return
        }

        isModelHeldForDictation = true
        textTransformer.prewarm(request: request)
    }

    var requiresDeterministicVariantsForOutputProcessing: Bool {
        selectedStyleProvider().usesModelRewrite
    }

    func processOutputText(_ baseText: String) async -> DictationPipelineTextProcessingResult {
        guard let request = transformRequest(for: baseText, languageCode: nil, deterministicVariants: []) else {
            return .unchanged(baseText)
        }

        isModelHeldForDictation = true
        let result = await textTransformer.transform(request)
        let errors = result.errors.map(\.message)
        return DictationPipelineTextProcessingResult(
            text: result.finalText,
            duration: result.duration,
            applied: result.applied,
            styleIdentifier: result.styleIdentifier.nilIfEmpty,
            chunkCount: result.chunkCount,
            errorDescription: errors.joined(separator: "; ").nilIfEmpty,
            errors: errors,
            processingMode: result.processingMode
        )
    }

    func processOutputText(_ context: DictationPipelineTextProcessingContext) async -> DictationPipelineTextProcessingResult {
        guard let request = transformRequest(
            for: context.baseText,
            languageCode: context.languageCode,
            deterministicVariants: styleRewriteVariants(from: context.deterministicVariants)
        ) else {
            return .unchanged(context.baseText)
        }

        isModelHeldForDictation = true
        let result = await textTransformer.transform(request)
        let errors = result.errors.map(\.message)
        return DictationPipelineTextProcessingResult(
            text: result.finalText,
            duration: result.duration,
            applied: result.applied,
            styleIdentifier: result.styleIdentifier.nilIfEmpty,
            chunkCount: result.chunkCount,
            errorDescription: errors.joined(separator: "; ").nilIfEmpty,
            errors: errors,
            processingMode: result.processingMode
        )
    }

    /// Ends a dictation's use of the model.
    func releasePrewarmSession(reason: String) async {
        isModelHeldForDictation = false
        await releaseModelIfUnused(reason: reason)
    }

    /// Lets go of the model whatever still uses it, for when nothing is left to answer.
    func releaseModel(reason: String) async {
        isModelHeldForDictation = false
        endExpectingRestyle()
        await releaseResources(reason)
    }

    func handleKeyboardStyleRewritePreparation() {
        guard let preparation = KeyVoxIPCBridge.consumeStyleRewritePreparation() else {
            return
        }

        prepareForKeyboardStyleRewrite(preparation)
    }

    /// Loads the model for a restyle the keyboard is likely to ask for in a moment. The keyboard
    /// says nothing when it does not come to that, so the model is released again once the time
    /// limit has passed. A model already in use is left alone, and so is a request older than the
    /// limit, which reaches a process that was suspended when it was sent long after the hold.
    func prepareForKeyboardStyleRewrite(_ preparation: KeyVoxStyleRewriteIPCPreparation) {
        guard .seconds(Date().timeIntervalSince(preparation.createdAt)) < expectedRestyleTimeLimit,
              !isModelHeldForDictation, activeRestyleCount == 0,
              let style = StyleRewriteStyle(rawValue: preparation.styleIdentifier),
              let request = StyleRewriteDictationConfiguration.request(
                  for: style,
                  baseText: "",
                  languageCode: nil,
                  deterministicVariants: []
              ) else {
            return
        }

        endExpectingRestyle()
        expectedRestyleTimeout = Task {
            try? await Task.sleep(for: expectedRestyleTimeLimit)
            guard !Task.isCancelled else { return }
            expectedRestyleTimeout = nil
            await releaseModelIfUnused(reason: "keyboard-restyle-not-requested")
        }
        textTransformer.prewarm(request: request)
    }

    func handleKeyboardStyleRewriteRequest() async {
        guard let request = KeyVoxIPCBridge.consumeStyleRewriteRequest() else {
            return
        }

        await answerKeyboardStyleRewriteRequest(request) { response in
            KeyVoxIPCBridge.writeStyleRewriteResponse(response)
        }
    }

    /// Rewrites a keyboard's restyle request in its Vibe, delivers the response, and then lets go
    /// of the model; the containing app and the Transcription AU extension both answer keyboard
    /// restyles with it.
    func answerKeyboardStyleRewriteRequest(
        _ request: KeyVoxStyleRewriteIPCRequest,
        deliver: @MainActor (KeyVoxStyleRewriteIPCResponse) -> Void
    ) async {
        activeRestyleCount += 1
        endExpectingRestyle()
        let response = await keyboardStyleRewriteResponse(for: request)
        activeRestyleCount -= 1
        deliver(response)
        await releaseModelIfUnused(reason: "keyboard-restyle-answered")
    }

    private func keyboardStyleRewriteResponse(
        for request: KeyVoxStyleRewriteIPCRequest
    ) async -> KeyVoxStyleRewriteIPCResponse {
        guard let style = StyleRewriteStyle(rawValue: request.styleIdentifier) else {
            return KeyVoxStyleRewriteIPCResponse(
                id: request.id,
                text: nil,
                duration: 0,
                applied: false,
                chunkCount: 0,
                errorMessage: "invalidStyle"
            )
        }

        guard let transformRequest = StyleRewriteDictationConfiguration.request(
            for: style,
            baseText: request.baseText,
            languageCode: request.languageCode,
            deterministicVariants: []
        ) else {
            return KeyVoxStyleRewriteIPCResponse(
                id: request.id,
                text: request.baseText,
                duration: 0,
                applied: false,
                chunkCount: request.baseText.isEmpty ? 0 : 1,
                errorMessage: nil
            )
        }

        let result = await textTransformer.transform(transformRequest)
        log(
            "keyboardResult id=\(request.id.uuidString) style=\(request.styleIdentifier) applied=\(result.applied) mode=\(result.processingMode ?? "nil") final=\(debugText(result.finalText))"
        )
        let errorMessage = result.errors.map(\.message).joined(separator: "; ").nilIfEmpty
        return KeyVoxStyleRewriteIPCResponse(
            id: request.id,
            text: result.finalText,
            duration: result.duration,
            applied: result.applied,
            chunkCount: result.chunkCount,
            errorMessage: errorMessage
        )
    }

    func recordLatestArtifact(
        from result: DictationPipelineResult,
        selectedText: String
    ) {
        guard !result.wasLikelyNoSpeech else {
            artifactStore.clear()
            return
        }

        let variants: [DictationTextVariantArtifact]
        if let styleIdentifier = result.textTransformationStyleIdentifier {
            variants = [
                DictationTextVariantArtifact(
                    styleIdentifier: styleIdentifier,
                    text: result.uncappedFinalText,
                    duration: result.textTransformationDuration,
                    chunkCount: result.textTransformationChunkCount,
                    applied: result.textTransformationApplied,
                    errors: result.textTransformationErrors
                )
            ]
        } else {
            variants = []
        }

        artifactStore.save(
            DictationUtteranceArtifact(
                id: result.id,
                languageCode: result.languageCode,
                rawText: result.rawText,
                baseText: result.baseText,
                selectedText: selectedText,
                selectedUncappedText: result.uncappedFinalText,
                selectedStyleIdentifier: result.textTransformationStyleIdentifier,
                baseParagraphsEnabled: result.baseParagraphsEnabled,
                baseListsEnabled: result.baseListsEnabled,
                variants: variants,
                deterministicVariants: result.deterministicVariants.map { variant in
                    DictationDeterministicTextVariantArtifact(
                        paragraphsEnabled: variant.paragraphsEnabled,
                        listsEnabled: variant.listsEnabled,
                        text: variant.text
                    )
                },
                inferenceDuration: result.inferenceDuration,
                textTransformationDuration: result.textTransformationDuration,
                createdAt: Date()
            )
        )
    }

    /// A dictation or restyle that still needs the model releases it when it ends.
    private func releaseModelIfUnused(reason: String) async {
        guard !isModelHeldForDictation, activeRestyleCount == 0, expectedRestyleTimeout == nil else { return }
        await releaseResources(reason)
    }

    private func endExpectingRestyle() {
        expectedRestyleTimeout?.cancel()
        expectedRestyleTimeout = nil
    }

    private func transformRequest(
        for baseText: String,
        languageCode: String?,
        deterministicVariants: [StyleRewriteInputVariant]
    ) -> TextTransformRequest? {
        StyleRewriteDictationConfiguration.request(
            for: selectedStyleProvider(),
            baseText: baseText,
            languageCode: languageCode,
            deterministicVariants: deterministicVariants
        )
    }

    private func styleRewriteVariants(
        from variants: [DictationPipelineResult.DeterministicTextVariant]
    ) -> [StyleRewriteInputVariant] {
        variants.map { variant in
            StyleRewriteInputVariant(
                paragraphsEnabled: variant.paragraphsEnabled,
                listsEnabled: variant.listsEnabled,
                text: variant.text
            )
        }
    }

    private func log(_ message: String) {
        #if DEBUG
        NSLog("[StyleRewritePipelineCoordinator] %@", message)
        #endif
    }

    private func debugText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\t", with: "\\t")
    }
}
