import Foundation

extension LlamaLocalLanguageModel {
    /// Starts the runtime in the background, ahead of the first model load and without loading a model.
    ///
    /// ggml compiles its Metal kernels from source when the runtime starts. macOS keeps the result for later launches,
    /// so only the first start on a Mac is slow.
    @_spi(RuntimePreparation)
    public static func prepareRuntime() {
        // A model load that arrives meanwhile waits for this start and does not raise its priority,
        // so a lower one would make that wait longer than starting the runtime with the model.
        DispatchQueue.global(qos: .userInitiated).async {
            _ = initializeCoreRuntime
        }
    }
}
