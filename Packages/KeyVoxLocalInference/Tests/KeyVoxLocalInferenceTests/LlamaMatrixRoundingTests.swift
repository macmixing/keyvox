import XCTest
import llama

/// Rewrites pick the highest-scoring token, so a change in the last bit of a matrix product can change a word. These
/// tests fail when an engine update rounds differently from the engine the Vibes adapters were validated on.
///
/// They cover the iPhone and iPad binary and are skipped on the others. `Artifacts/check-llama-ios-rounding.sh` runs
/// them on a Mac.
#if arch(arm64)
final class LlamaMatrixRoundingTests: XCTestCase {
    /// Checksums of products from the official llama.cpp `b9093` iPhone binary.
    private static let releasedChecksums: [(weights: Weights, tokens: Int, checksum: UInt64)] = [
        (Weights(type: GGML_TYPE_Q5_0, rows: 896, width: 896), 1, 0x5d8a_7982_81e5_b83e),
        (Weights(type: GGML_TYPE_Q8_0, rows: 896, width: 896), 1, 0x9d44_ddb2_89f4_a49b),
        (Weights(type: GGML_TYPE_Q4_K, rows: 896, width: 4864), 1, 0x3f62_6ab0_7821_ce56),
        (Weights(type: GGML_TYPE_Q6_K, rows: 896, width: 4864), 1, 0xc8b7_353a_e26a_9209),
        (Weights(type: GGML_TYPE_F32, rows: 16, width: 896), 1, 0xd3cf_e34a_e64d_2b77),
        (Weights(type: GGML_TYPE_F32, rows: 896, width: 16), 1, 0xac50_3c70_67eb_6732),
        (Weights(type: GGML_TYPE_F32, rows: 16, width: 896), 8, 0x5092_c2ef_535e_a497),
        (Weights(type: GGML_TYPE_F32, rows: 896, width: 16), 8, 0xa815_17e5_afc4_29ea),
    ]

    private static let quantizedWeights = releasedChecksums.map(\.weights).filter { ggml_is_quantized($0.type) }

    private let setExactSmallBatches: (@convention(c) (Bool) -> Void)? = {
        let function = ggml_backend_reg_get_proc_address(
            ggml_backend_cpu_reg(),
            "ggml_backend_cpu_set_exact_small_batches"
        )
        return function.map { unsafeBitCast($0, to: (@convention(c) (Bool) -> Void).self) }
    }()

    override func setUpWithError() throws {
        try XCTSkipIf(setExactSmallBatches == nil, "This binary does not have the patched CPU kernels.")
    }

    override func tearDown() {
        setExactSmallBatches?(false)
    }

    func testProductsMatchTheReleasedEngine() {
        for (weights, tokens, checksum) in Self.releasedChecksums {
            let product = weights.product(with: Self.input(tokens: tokens, width: weights.width))
            XCTAssertEqual(Self.checksum(of: product), checksum, "\(weights.description), \(tokens) tokens")
        }
    }

    func testQuantizedProductsDoNotDependOnHowManyTokensAreDecodedTogether() {
        for weights in Self.quantizedWeights {
            assertBatchesMatchSingleTokens(weights)
        }
    }

    func testExactSmallBatchesMatchSingleTokensForEveryKindOfWeights() {
        // The narrow ones are what adapters of another rank use.
        let otherAdapters = [8, 24].flatMap { rank in
            [Weights(type: GGML_TYPE_F32, rows: rank, width: 896), Weights(type: GGML_TYPE_F32, rows: 896, width: rank)]
        }
        for weights in Self.releasedChecksums.filter({ $0.tokens == 1 }).map(\.weights) + otherAdapters {
            assertBatchesMatchSingleTokens(weights, exactSmallBatches: true)
        }
    }

    func testPromptProductsMatchAccelerateOnTheWholeMatrix() {
        for weights in Self.quantizedWeights {
            for tokens in [32, 33, 114, 512] {
                let input = Self.input(tokens: tokens, width: weights.width)
                let product = weights.product(with: input)
                XCTAssertEqual(product.count, tokens * weights.rows)
                XCTAssertTrue(
                    Self.haveSameBits(product, weights.wholeMatrixProduct(with: input)[...]),
                    "\(weights.description), \(tokens) tokens"
                )
            }
        }
    }

    private func assertBatchesMatchSingleTokens(
        _ weights: Weights,
        exactSmallBatches: Bool = false,
        line: UInt = #line
    ) {
        let input = Self.input(tokens: 31, width: weights.width)
        setExactSmallBatches?(false)
        let oneByOne = (0..<31).flatMap { token in
            weights.product(with: Array(input[(token * weights.width)..<((token + 1) * weights.width)]))
        }
        XCTAssertEqual(oneByOne.count, 31 * weights.rows, line: line)
        setExactSmallBatches?(exactSmallBatches)
        for tokens in 2...31 {
            let together = weights.product(with: Array(input.prefix(tokens * weights.width)))
            XCTAssertTrue(
                Self.haveSameBits(together, oneByOne.prefix(tokens * weights.rows)),
                "\(weights.description), \(tokens) tokens",
                line: line
            )
        }
    }

    private static func input(tokens: Int, width: Int) -> [Float] {
        var generator = Generator(state: 1)
        return (0..<(tokens * width)).map { _ in generator.nextFloat() }
    }

    private static func haveSameBits(_ lhs: [Float], _ rhs: ArraySlice<Float>) -> Bool {
        lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { $0.bitPattern == $1.bitPattern }
    }

    private static func checksum(of values: [Float]) -> UInt64 {
        values.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1.bitPattern)) &* 0x100_0000_01b3 }
    }
}

/// A repeatable weight matrix in one of the formats the rewrite model and its adapters use.
private struct Weights: CustomStringConvertible {
    let type: ggml_type
    let rows: Int
    let width: Int
    private let bytes: [UInt8]

    init(type: ggml_type, rows: Int, width: Int) {
        self.type = type
        self.rows = rows
        self.width = width

        var generator = Generator(state: 2)
        guard ggml_is_quantized(type) else {
            bytes = (0..<(rows * width)).flatMap { _ in withUnsafeBytes(of: generator.nextFloat() * 0.05, Array.init) }
            return
        }
        // Any bytes make valid blocks except for the half-precision scales, which get small ordinary values.
        let blockSize = ggml_type_size(type)
        let scaleOffsets = type == GGML_TYPE_Q6_K ? [blockSize - 2] : type == GGML_TYPE_Q4_K ? [0, 2] : [0]
        var bytes = (0..<(rows * ggml_row_size(type, Int64(width)))).map { _ in UInt8(truncatingIfNeeded: generator.next()) }
        for block in stride(from: 0, to: bytes.count, by: blockSize) {
            for offset in scaleOffsets {
                let scale = ggml_fp32_to_fp16(0.001 + 0.004 * abs(generator.nextFloat()))
                bytes[block + offset] = UInt8(truncatingIfNeeded: scale)
                bytes[block + offset + 1] = UInt8(scale >> 8)
            }
        }
        self.bytes = bytes
    }

    var description: String {
        "\(String(cString: ggml_type_name(type))) \(rows)x\(width)"
    }

    /// The product the CPU engine computes, one row of results per token.
    func product(with input: [Float]) -> [Float] {
        Self.multiply(type: type, rows: rows, width: width, weights: bytes, input: input) { context, graph in
            ggml_graph_compute_with_ctx(context, graph, 2)
        }
    }

    /// The same product with the weights expanded to floats first and multiplied in a single Accelerate call.
    func wholeMatrixProduct(with input: [Float]) -> [Float] {
        var expanded = [Float](repeating: 0, count: rows * width)
        ggml_get_type_traits(type).pointee.to_float(bytes, &expanded, Int64(expanded.count))
        let weights = expanded.withUnsafeBytes(Array.init)
        return Self.multiply(type: GGML_TYPE_F32, rows: rows, width: width, weights: weights, input: input) { _, graph in
            let backend = ggml_backend_blas_init()
            defer { ggml_backend_free(backend) }
            return ggml_backend_graph_compute(backend, graph)
        }
    }

    private static func multiply(
        type: ggml_type,
        rows: Int,
        width: Int,
        weights: [UInt8],
        input: [Float],
        compute: (OpaquePointer, OpaquePointer) -> ggml_status
    ) -> [Float] {
        let tokens = input.count / width
        let memorySize = weights.count + 4 * (input.count * MemoryLayout<Float>.size + rows * tokens) + (16 << 20)
        guard let context = ggml_init(ggml_init_params(mem_size: memorySize, mem_buffer: nil, no_alloc: false)),
              let graph = ggml_new_graph(context),
              let weightTensor = ggml_new_tensor_2d(context, type, Int64(width), Int64(rows)),
              let inputTensor = ggml_new_tensor_2d(context, GGML_TYPE_F32, Int64(width), Int64(tokens)),
              let output = ggml_mul_mat(context, weightTensor, inputTensor) else {
            return []
        }
        defer { ggml_free(context) }

        weights.withUnsafeBytes { ggml_get_data(weightTensor).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        input.withUnsafeBytes { ggml_get_data(inputTensor).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        ggml_build_forward_expand(graph, output)
        guard compute(context, graph) == GGML_STATUS_SUCCESS else { return [] }
        return Array(UnsafeBufferPointer(start: ggml_get_data_f32(output), count: rows * tokens))
    }
}

/// SplitMix64, so the values are the same on every run and device.
private struct Generator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var value = state
        value = (value ^ (value >> 30)) &* 0xbf58_476d_1ce4_e5b9
        value = (value ^ (value >> 27)) &* 0x94d0_49bb_1331_11eb
        return value ^ (value >> 31)
    }

    /// Between -1 and 1.
    mutating func nextFloat() -> Float {
        Float(Int32(truncatingIfNeeded: next() >> 40) - 0x80_0000) / 0x80_0000
    }
}
#endif
