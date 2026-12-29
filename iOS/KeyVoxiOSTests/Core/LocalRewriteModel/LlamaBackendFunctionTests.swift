import Foundation
import Testing
@testable import KeyVoxLocalInference

struct LlamaBackendFunctionTests {
    // Whisper is loaded here as it is in the app, and offers a function of the same name.
    @Test func findsFunctionsInTheLlamaLibrary() throws {
        _ = LlamaLocalLanguageModel.initializeCoreRuntime
        let function = try #require(LlamaBackendFunction.address(of: "ggml_backend_set_n_threads", backend: "CPU"))
        var info = Dl_info()

        #expect(dladdr(function, &info) != 0)
        #expect(String(cString: info.dli_fname).hasSuffix("llama.framework/llama"))
    }
}
