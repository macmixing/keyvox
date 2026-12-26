import Foundation
@preconcurrency import llama

extension LlamaLocalLanguageModel {
    /// Returns the loaded model with a context that holds `requiredTokenCount` tokens, growing a smaller one.
    func loadModelIfNeeded(
        configuration: LocalLanguageModelConfiguration,
        holding requiredTokenCount: Int
    ) throws -> LlamaLoadedModel {
        let currentTokenCount = try Int(llama_n_ctx(loadModelIfNeeded(configuration: configuration).context))
        if currentTokenCount < requiredTokenCount {
            try growContext(
                to: LlamaContextSize.tokenCount(holding: requiredTokenCount, limit: configuration.contextTokenLimit),
                configuration: configuration
            )
        }
        return try loadModelIfNeeded(configuration: configuration)
    }

    private func growContext(to contextTokenCount: Int, configuration: LocalLanguageModelConfiguration) throws {
        guard let gpuLayerCount = loadedModel?.gpuLayerCount else { return }

        do {
            try loadedModel?.replaceContext { model, adapter in
                let context = try makeContext(
                    model: model,
                    configuration: configuration,
                    gpuLayerCount: gpuLayerCount,
                    contextTokenCount: contextTokenCount
                )
                if let adapter {
                    let status = attachAdapter(adapter, to: context)
                    guard status == 0 else {
                        llama_free(context)
                        throw LocalLanguageModelError.adapterAttachFailed(code: status)
                    }
                }
                return context
            }
        } catch {
            // The model has no context left, so it is released before the fallback or the next request loads it again.
            loadedModel = nil
            guard gpuLayerCount != 0, case LocalLanguageModelError.contextCreateFailed = error else {
                throw error
            }
            diagnosticLog("gpu-offload mode=\(gpuOffloadMode.logLabel) fallback=cpu reason=contextCreateFailed")
            loadedModel = try loadModelOnCPU(configuration: configuration, contextTokenCount: contextTokenCount)
        }
    }

    func makeContext(
        model: OpaquePointer,
        configuration: LocalLanguageModelConfiguration,
        gpuLayerCount: Int32,
        contextTokenCount: Int
    ) throws -> OpaquePointer {
        var contextParameters = llama_context_default_params()
        contextParameters.n_ctx = UInt32(max(contextTokenCount, 1))
        contextParameters.n_batch = UInt32(max(configuration.batchTokenCount, 1))
        contextParameters.n_ubatch = UInt32(max(configuration.batchTokenCount, 1))
        contextParameters.n_threads = Int32(max(configuration.threadCount, 1))
        contextParameters.n_threads_batch = Int32(max(configuration.batchThreadCount, 1))
        contextParameters.offload_kqv = gpuLayerCount != 0
        contextParameters.op_offload = gpuLayerCount != 0
        contextParameters.embeddings = false

        guard let context = contextFactory.makeContext(model: model, parameters: contextParameters) else {
            throw LocalLanguageModelError.contextCreateFailed
        }
        return context
    }

    func attachAdapter(_ adapter: OpaquePointer, to context: OpaquePointer) -> Int32 {
        var adapters: [OpaquePointer?] = [adapter]
        var scales: [Float] = [adapterScale]
        return adapters.withUnsafeMutableBufferPointer { adapterBuffer in
            scales.withUnsafeMutableBufferPointer { scaleBuffer in
                llama_set_adapters_lora(
                    context,
                    adapterBuffer.baseAddress,
                    adapterBuffer.count,
                    scaleBuffer.baseAddress
                )
            }
        }
    }
}
