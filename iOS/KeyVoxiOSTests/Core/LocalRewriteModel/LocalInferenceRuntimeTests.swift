import Foundation
import Testing
@testable import KeyVoxLocalInference

struct LocalInferenceRuntimeTests {
    // The llama and whisper modules declare the same ggml types differently, so this target, which already
    // sees whisper's, looks the function up instead of importing llama.
    @Test func runtimeRegistersNoGPUDevice() throws {
        _ = LlamaLocalLanguageModel.initializeCoreRuntime
        let loadedImages = UnsafeMutableRawPointer(bitPattern: -2)
        let symbol = try #require(dlsym(loadedImages, "llama_supports_gpu_offload"))
        let supportsGPUOffload = unsafeBitCast(symbol, to: (@convention(c) () -> Bool).self)

        #expect(!supportsGPUOffload())
    }
}
