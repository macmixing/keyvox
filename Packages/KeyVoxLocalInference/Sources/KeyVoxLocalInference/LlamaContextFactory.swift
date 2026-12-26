import Foundation
@preconcurrency import llama

/// Creates llama contexts. The parameters stay behind this class because a llama type stored in the public model would
/// load llama's headers into the apps, where they clash with the ones Whisper bundles.
class LlamaContextFactory {
    func makeContext(model: OpaquePointer, parameters: llama_context_params) -> OpaquePointer? {
        llama_init_from_model(model, parameters)
    }
}
