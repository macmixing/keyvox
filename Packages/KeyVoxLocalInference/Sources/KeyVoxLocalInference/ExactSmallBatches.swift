@preconcurrency import llama

/// Reads a few tokens in one GPU pass that leaves the numbers one token at a time would.
///
/// Only the patched Mac library in `Artifacts` offers this. The lookup finds nothing in an official library, and
/// tokens then have to be read one at a time.
enum ExactSmallBatches {
    /// Above eight tokens the library multiplies with other kernels, which round differently.
    static let largestTokenCount = 8

    static var maximumTokenCount: Int {
        setEnabled == nil ? 1 : largestTokenCount
    }

    /// Applies to graphs computed from the calling thread while `body` runs.
    static func perform<Result>(_ body: () throws -> Result) rethrows -> Result {
        setEnabled?(true)
        defer { setEnabled?(false) }
        return try body()
    }

    private static let setEnabled: (@convention(c) (Bool) -> Void)? = {
        guard let metal = ggml_backend_reg_by_name("MTL"),
              let function = ggml_backend_reg_get_proc_address(metal, "ggml_backend_metal_set_exact_small_batches") else {
            return nil
        }
        return unsafeBitCast(function, to: (@convention(c) (Bool) -> Void).self)
    }()
}
