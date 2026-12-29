@preconcurrency import llama

/// Reads several tokens in one GPU pass that gives the numbers one token at a time would.
///
/// Only the patched Mac library in `Artifacts` offers this. The lookup finds nothing in an official one.
enum SingleTokenKernels {
    private static let largestPass = 32
    /// The library adds up attention in another order once the memory holds more than this many tokens, and in a third
    /// one from twice as many. A pass that crosses such a point would use one order for all its tokens.
    private static let memoryStep = 2048

    static var isAvailable: Bool { setEnabled != nil }

    /// How many tokens one pass that starts at `position` can read.
    static func passLimit(at position: Int32) -> Int {
        min(largestPass, memoryStep - Int(position) % memoryStep)
    }

    /// Applies to passes started from the calling thread while `body` runs.
    static func perform<Result>(_ body: () throws -> Result) rethrows -> Result {
        setEnabled?(true)
        defer { setEnabled?(false) }
        return try body()
    }

    private static let setEnabled: (@convention(c) (Bool) -> Void)? = {
        LlamaBackendFunction.address(of: "ggml_backend_metal_set_single_token_kernels", backend: "MTL")
            .map { unsafeBitCast($0, to: (@convention(c) (Bool) -> Void).self) }
    }()
}
