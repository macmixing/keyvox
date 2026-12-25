import Foundation
@preconcurrency import llama

public final class LlamaLocalLanguageModel: LocalLanguageModelGenerating, @unchecked Sendable {
    public typealias DiagnosticLogHandler = @Sendable (String) -> Void

    static let initializeCoreRuntime: Void = {
        if ProcessInfo.processInfo.environment["LLAMALOG"] == nil { llama_log_set({ _, _, _ in }, nil) }
        llama_backend_init()
    }()

    static let initializeGPUBackends: Void = {
        _ = initializeCoreRuntime
        ggml_backend_load_all()
    }()

    let modelURL: URL
    public let adapterURL: URL?
    let fileManager: FileManager
    let inferenceQueue: DispatchQueue
    let adapterScale: Float
    let gpuOffloadMode: LocalLanguageModelGPUOffloadMode
    let diagnosticLog: DiagnosticLogHandler
    var loadedModel: LlamaLoadedModel?
    /// Prototype switch: the system prompt that `prepare` reads ahead.
    nonisolated(unsafe) public static var systemPromptToPrepare: String?
    public static var stats: (passes: Int, exactTokens: Int, wrongTies: Int, ties: Int) { get { DraftedReplyWriter.stats } set { DraftedReplyWriter.stats = newValue } }

    private static let defaultDiagnosticLog: DiagnosticLogHandler = { message in
        #if DEBUG
        NSLog("[KeyVoxLocalInference] %@", message)
        #else
        _ = message
        #endif
    }

    public var hasLoRAAdapter: Bool {
        adapterURL != nil
    }

    public init(
        modelURL: URL,
        adapterURL: URL? = nil,
        adapterScale: Float = 1.0,
        gpuOffloadMode: LocalLanguageModelGPUOffloadMode = .disabled,
        fileManager: FileManager = .default,
        inferenceQueue: DispatchQueue = DispatchQueue(label: "com.cueit.keyvox.local-inference.llama-cpu"),
        diagnosticLog: DiagnosticLogHandler? = nil
    ) {
        self.modelURL = modelURL
        self.adapterURL = adapterURL
        self.adapterScale = adapterScale
        self.gpuOffloadMode = gpuOffloadMode
        self.fileManager = fileManager
        self.inferenceQueue = inferenceQueue
        self.diagnosticLog = diagnosticLog ?? Self.defaultDiagnosticLog
    }

    public func generate(
        _ request: LocalLanguageModelGenerationRequest,
        configuration: LocalLanguageModelConfiguration
    ) async throws -> LocalLanguageModelGenerationResult {
        let cancellation = LocalInferenceCancellationToken()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                inferenceQueue.async { [self] in
                    do {
                        let result = try generateSynchronously(
                            request,
                            configuration: configuration,
                            cancellation: cancellation
                        )
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    public func prepare(
        configuration: LocalLanguageModelConfiguration
    ) async throws -> LocalLanguageModelPreparationResult {
        try await withCheckedThrowingContinuation { continuation in
            inferenceQueue.async { [self] in
                do {
                    let result = try prepareSynchronously(configuration: configuration)
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public func unload() async {
        await withCheckedContinuation { continuation in
            inferenceQueue.async { [self] in
                loadedModel = nil
                continuation.resume()
            }
        }
    }

    func prepareSynchronously(
        configuration: LocalLanguageModelConfiguration
    ) throws -> LocalLanguageModelPreparationResult {
        let loaded = try loadModelIfNeeded(configuration: configuration)
        let loadDuration = loaded.lastLoadDuration
        loaded.lastLoadDuration = nil
        llama_set_n_threads(
            loaded.context,
            Int32(max(configuration.threadCount, 1)),
            Int32(max(configuration.batchThreadCount, 1))
        )
        if let systemPrompt = Self.systemPromptToPrepare, loaded.supportsDrafting {
            let prefix = try tokenize("<|im_start|>system\n\(systemPrompt)<|im_end|>\n<|im_start|>user\n", loadedModel: loaded, addSpecial: false, parseSpecial: true)
            if prefix != loaded.readPrefix {
                llama_memory_clear(llama_get_memory(loaded.context), true)
                _ = try decode(tokens: prefix, startingAt: 0, context: loaded.context)
                llama_synchronize(loaded.context)
                loaded.readPrefix = prefix
            }
        } else {
            loaded.readPrefix = []
            llama_memory_clear(llama_get_memory(loaded.context), true)
        }
        return LocalLanguageModelPreparationResult(loadDuration: loadDuration)
    }

    func generateSynchronously(
        _ request: LocalLanguageModelGenerationRequest,
        configuration: LocalLanguageModelConfiguration,
        cancellation: LocalInferenceCancellationToken
    ) throws -> LocalLanguageModelGenerationResult {
        try cancellation.checkCancellation()

        let totalStart = Date()
        let loaded = try loadModelIfNeeded(configuration: configuration)
        let loadDuration = loaded.lastLoadDuration
        loaded.lastLoadDuration = nil
        llama_set_n_threads(
            loaded.context,
            Int32(max(configuration.threadCount, 1)),
            Int32(max(configuration.batchThreadCount, 1))
        )
        if !loaded.supportsDrafting { llama_memory_clear(llama_get_memory(loaded.context), true) }

        let prompt = try formattedPrompt(for: request, loadedModel: loaded)
        let promptTokens = try tokenize(
            prompt,
            loadedModel: loaded,
            addSpecial: request.addsSpecialTokens,
            parseSpecial: true
        )

        guard promptTokens.count < configuration.contextTokenLimit else {
            throw LocalLanguageModelError.promptTooLong(
                inputTokenCount: promptTokens.count,
                contextTokenLimit: configuration.contextTokenLimit
            )
        }

        var generatedText = ""
        var outputTokenCount = 0
        let prefillStart = Date()
        var prefillDuration: TimeInterval = 0
        var decodeStart = prefillStart

        if loaded.supportsDrafting, let sourceText = request.userPrompt {
            let source = try tokenize(sourceText, loadedModel: loaded, addSpecial: false, parseSpecial: true)
            // Passes under this size use other kernels, so the prompt has to be split into the same kind of passes as usual.
            let smallest = DraftedReplyWriter.smallestWidePart, batchLimit = Int(llama_n_batch(loaded.context))
            let usualEnd = (promptTokens.count - 1) % batchLimit + 1
            let prefix = loaded.readPrefix
            let shared = usualEnd >= smallest && promptTokens.starts(with: prefix)
                && promptTokens.count - prefix.count + min(source.count, DraftedReplyWriter.widestPass) >= smallest
                && (promptTokens.count - prefix.count) % batchLimit >= 5 ? prefix.count : 0
            if shared == 0 { loaded.readPrefix = [] }
            let runtime = LlamaDraftedReplyRuntime(languageModel: self, loadedModel: loaded)
            runtime.forget(from: Int32(shared))
            if ProcessInfo.processInfo.environment["TRACE"] != nil {
                func show(_ t: some Sequence<Int32>) -> String { t.map { tokenText($0, vocab: loaded.vocab) }.joined(separator: "|") }
                print("== \(sourceText)")
                DraftedReplyWriter.trace = { g, a, n, c in print("   ok[\(show(g[..<a]))] BAD[\(show(g[a...].prefix(3)))] -> [\(show([n]))] then \(show(c.prefix(14)))") }
            }
            let reply = try DraftedReplyWriter(
                runtime: runtime,
                batchLimit: Int(llama_n_batch(loaded.context)),
                positionLimit: Int32(llama_n_ctx(loaded.context)),
                maximumTokenCount: max(request.maximumTokenCount, 1),
                sharesPromptPass: usualEnd >= smallest,
                checkCancellation: cancellation.checkCancellation
            ).write(prompt: Array(promptTokens[shared...]), startingAt: Int32(shared), source: source)
            generatedText = reply.map { tokenText($0, vocab: loaded.vocab) }.joined()
            outputTokenCount = reply.count
        } else {
            var currentPosition = try decodePrefill(tokens: promptTokens, context: loaded.context)
            prefillDuration = Date().timeIntervalSince(prefillStart)
            let sampler = llama_sampler_init_greedy()
            defer {
                if let sampler {
                    llama_sampler_free(sampler)
                }
            }
            guard let sampler else {
                throw LocalLanguageModelError.contextCreateFailed
            }
            decodeStart = Date()
            for _ in 0..<max(request.maximumTokenCount, 1) {
                try cancellation.checkCancellation()

                let token = llama_sampler_sample(sampler, loaded.context, -1)
                if llama_vocab_is_eog(loaded.vocab, token) {
                    break
                }

                llama_sampler_accept(sampler, token)
                generatedText += tokenText(token, vocab: loaded.vocab)
                outputTokenCount += 1
                currentPosition = try decode(tokens: [token], startingAt: currentPosition, context: loaded.context, needsLogits: true)
            }
        }

        let decodeDuration = Date().timeIntervalSince(decodeStart)
        let totalDuration = Date().timeIntervalSince(totalStart)
        let trimmedText = generatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            throw LocalLanguageModelError.emptyOutput
        }
        guard outputTokenCount < max(request.maximumTokenCount, 1) else {
            throw LocalLanguageModelError.outputTruncated(maximumTokenCount: max(request.maximumTokenCount, 1))
        }

        return LocalLanguageModelGenerationResult(
            text: trimmedText,
            metrics: LocalLanguageModelGenerationMetrics(
                loadDuration: loadDuration,
                inputTokenCount: promptTokens.count,
                outputTokenCount: outputTokenCount,
                reachedMaximumTokenCount: false,
                prefillDuration: prefillDuration,
                decodeDuration: decodeDuration,
                totalDuration: totalDuration
            )
        )
    }
}
