import Foundation
@preconcurrency import llama

final class LlamaLoadedModel {
    let model: OpaquePointer
    /// Missing only after a failed replacement.
    private(set) var context: OpaquePointer?
    let vocab: OpaquePointer
    let adapter: OpaquePointer?
    let gpuLayerCount: Int32
    let canDraft: Bool
    var lastLoadDuration: TimeInterval?

    init(
        model: OpaquePointer,
        context: OpaquePointer,
        vocab: OpaquePointer,
        adapter: OpaquePointer?,
        gpuLayerCount: Int32,
        canDraft: Bool,
        lastLoadDuration: TimeInterval?
    ) {
        self.model = model
        self.context = context
        self.vocab = vocab
        self.adapter = adapter
        self.gpuLayerCount = gpuLayerCount
        self.canDraft = canDraft
        self.lastLoadDuration = lastLoadDuration
    }

    /// Frees the current context first, so two contexts never take up memory together.
    func replaceContext(
        _ makeContext: (_ model: OpaquePointer, _ adapter: OpaquePointer?) throws -> OpaquePointer
    ) rethrows {
        freeContext()
        context = try makeContext(model, adapter)
    }

    private func freeContext() {
        guard let context else { return }
        // Freeing does not wait for the GPU, which may still be on the last token of a request that ended early.
        llama_synchronize(context)
        if adapter != nil {
            llama_set_adapters_lora(context, nil, 0, nil)
        }
        llama_free(context)
        self.context = nil
    }

    deinit {
        freeContext()
        if let adapter {
            llama_adapter_lora_free(adapter)
        }
        llama_model_free(model)
    }
}
