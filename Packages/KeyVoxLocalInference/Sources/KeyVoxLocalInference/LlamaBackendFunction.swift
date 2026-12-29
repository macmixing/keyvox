import Foundation
@preconcurrency import llama

/// Finds functions that only the patched llama library in `Artifacts` offers.
///
/// The apps also link whisper, which exports ggml functions under the same names. A direct call reaches whichever
/// library the app links first, and whisper's registry does not know these functions. The registry is therefore looked
/// up in the llama library itself.
enum LlamaBackendFunction {
    private typealias RegistryLookup = @convention(c) (UnsafePointer<CChar>) -> OpaquePointer?
    private typealias FunctionLookup = @convention(c) (OpaquePointer, UnsafePointer<CChar>) -> UnsafeMutableRawPointer?

    static func address(of name: String, backend: String) -> UnsafeMutableRawPointer? {
        guard let library,
              let registryLookup = dlsym(library, "ggml_backend_reg_by_name"),
              let functionLookup = dlsym(library, "ggml_backend_reg_get_proc_address"),
              let registry = unsafeBitCast(registryLookup, to: RegistryLookup.self)(backend) else {
            return nil
        }
        return unsafeBitCast(functionLookup, to: FunctionLookup.self)(registry, name)
    }

    /// Whisper has no function of this name, so the image that holds it is always llama's.
    nonisolated(unsafe) private static let library: UnsafeMutableRawPointer? = {
        let everyImage = UnsafeMutableRawPointer(bitPattern: -2)
        var info = Dl_info()
        guard let function = dlsym(everyImage, "llama_backend_init"), dladdr(function, &info) != 0 else {
            return nil
        }
        return dlopen(info.dli_fname, RTLD_NOLOAD | RTLD_LAZY)
    }()
}
