import XCTest
import llama

/// A token decoded alone splits a long history between threads, which takes part in the rounding of attention. Exact
/// small batches have to give every token of a batch the same split. Like the matrix tests, these cover the iPhone and
/// iPad binary and are skipped on the others.
#if arch(arm64)
final class LlamaAttentionRoundingTests: XCTestCase {
    private static let headWidth = 16
    private static let heads = 2
    private static let tokens = 31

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

    func testExactSmallBatchesMatchSingleTokensForEveryHistoryLength() {
        // Each history grows past the next multiple of 256 cells during the batch. The first one starts below the split.
        for history in [240, 500, 760] {
            for threads in [1, 2] {
                setExactSmallBatches?(false)
                let oneByOne = (0..<Self.tokens).map {
                    Self.attention(firstCell: history + $0, tokens: 1, threads: Int32(threads))
                }
                XCTAssertEqual(oneByOne[0].count, Self.headWidth * Self.heads)
                setExactSmallBatches?(true)
                for tokens in [2, 16, Self.tokens] {
                    XCTAssertEqual(
                        Self.attention(firstCell: history, tokens: tokens, threads: Int32(threads)),
                        oneByOne.prefix(tokens).flatMap { $0 },
                        "\(tokens) tokens after \(history) on \(threads) threads"
                    )
                }
            }
        }
    }

    /// The bits of the attention output for tokens in consecutive cells, each of which sees every cell up to its own.
    private static func attention(firstCell: Int, tokens: Int, threads: Int32) -> [UInt32] {
        let cells = (firstCell + tokens + 255) / 256 * 256
        let historyCount = headWidth * cells * heads
        let memorySize = 8 * historyCount + 16 * headWidth * heads * tokens + 4 * cells * tokens + (16 << 20)
        guard let context = ggml_init(ggml_init_params(mem_size: memorySize, mem_buffer: nil, no_alloc: false)),
              let graph = ggml_new_graph(context),
              let query = ggml_new_tensor_3d(context, GGML_TYPE_F32, Int64(headWidth), Int64(tokens), Int64(heads)),
              let keys = ggml_new_tensor_3d(context, GGML_TYPE_F16, Int64(headWidth), Int64(cells), Int64(heads)),
              let values = ggml_new_tensor_3d(context, GGML_TYPE_F16, Int64(headWidth), Int64(cells), Int64(heads)),
              let mask = ggml_new_tensor_2d(context, GGML_TYPE_F16, Int64(cells), Int64(tokens)),
              let output = ggml_flash_attn_ext(context, query, keys, values, mask, 0.125, 0, 0) else {
            return []
        }
        defer { ggml_free(context) }

        let queryValues = ggml_get_data_f32(query)!
        let maskValues = ggml_get_data(mask).assumingMemoryBound(to: ggml_fp16_t.self)
        let visible = ggml_fp32_to_fp16(0)
        let hidden = ggml_fp32_to_fp16(-.infinity)
        for token in 0..<tokens {
            let cell = firstCell + token
            for head in 0..<heads {
                for index in 0..<headWidth {
                    queryValues[(head * tokens + token) * headWidth + index] = value(cell, head, index, salt: 1)
                }
            }
            for other in 0..<cells {
                maskValues[token * cells + other] = other <= cell ? visible : hidden
            }
        }
        for (tensor, salt) in [(keys, 2), (values, 3)] {
            let data = ggml_get_data(tensor).assumingMemoryBound(to: ggml_fp16_t.self)
            for head in 0..<heads {
                for cell in 0..<cells {
                    for index in 0..<headWidth {
                        data[(head * cells + cell) * headWidth + index] =
                            ggml_fp32_to_fp16(value(cell, head, index, salt: salt))
                    }
                }
            }
        }

        ggml_build_forward_expand(graph, output)
        guard ggml_graph_compute_with_ctx(context, graph, threads) == GGML_STATUS_SUCCESS else { return [] }
        return UnsafeBufferPointer(start: ggml_get_data_f32(output), count: headWidth * heads * tokens).map(\.bitPattern)
    }

    /// A repeatable value between -1 and 1.
    private static func value(_ cell: Int, _ head: Int, _ index: Int, salt: Int) -> Float {
        let mixed = UInt32(truncatingIfNeeded: ((cell * 31 + head) * 67 + index) * 8 + salt) &* 2_654_435_761
        return Float(Int32(bitPattern: mixed ^ (mixed >> 15)) >> 8) / 0x80_0000
    }
}
#endif
