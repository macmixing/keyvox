import Foundation
import llama

/// Writes a model of a few kilobytes that always writes its first token, and an adapter that makes it stop instead.
struct TinyLlamaModelFiles {
    private static let embeddingLength: Int64 = 32
    private static let byteTokens = (0...UInt8.max).map { String(format: "<0x%02X>", $0) }
    private static let tokens = ["a", "<s>", "</s>", "<unk>"] + byteTokens
    private static let startTokenID: UInt32 = 1
    private static let endTokenID: UInt32 = 2
    private static let unknownTokenID: UInt32 = 3

    let directory: URL
    var modelURL: URL { directory.appendingPathComponent("model.gguf") }
    var adapterURL: URL { directory.appendingPathComponent("adapter.gguf") }

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TinyLlamaModelFiles-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try writeModel()
        try writeAdapter()
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func writeModel() throws {
        let width = Self.embeddingLength
        let vocabularySize = Int64(Self.tokens.count)

        try write(to: modelURL) { file, tensors in
            gguf_set_val_str(file, "general.architecture", "llama")
            gguf_set_val_u32(file, "llama.context_length", 32_768)
            gguf_set_val_u32(file, "llama.embedding_length", UInt32(width))
            gguf_set_val_u32(file, "llama.block_count", 1)
            gguf_set_val_u32(file, "llama.feed_forward_length", UInt32(width))
            gguf_set_val_u32(file, "llama.attention.head_count", 1)
            gguf_set_val_f32(file, "llama.attention.layer_norm_rms_epsilon", 1e-5)
            Self.setVocabulary(in: file)

            tensors.add("token_embd.weight", [width, vocabularySize]) { _ in 1 }
            tensors.add("output_norm.weight", [width]) { _ in 1 }
            tensors.add("output.weight", [width, vocabularySize]) { _ in 0 }
            tensors.add("blk.0.attn_norm.weight", [width]) { _ in 1 }
            tensors.add("blk.0.ffn_norm.weight", [width]) { _ in 1 }
            for name in ["attn_q", "attn_k", "attn_v", "attn_output", "ffn_gate", "ffn_down", "ffn_up"] {
                tensors.add("blk.0.\(name).weight", [width, width]) { _ in 0 }
            }
        }
    }

    private func writeAdapter() throws {
        try write(to: adapterURL) { file, tensors in
            gguf_set_val_str(file, "general.type", "adapter")
            gguf_set_val_str(file, "general.architecture", "llama")
            gguf_set_val_str(file, "adapter.type", "lora")
            gguf_set_val_f32(file, "adapter.lora.alpha", 1)
            tensors.add("output.weight.lora_a", [Self.embeddingLength, 1]) { _ in 1 }
            tensors.add("output.weight.lora_b", [1, Int64(Self.tokens.count)]) {
                $0 == Int(Self.endTokenID) ? 1 : 0
            }
        }
    }

    private static func setVocabulary(in file: OpaquePointer) {
        let types = [
            LLAMA_TOKEN_TYPE_NORMAL, LLAMA_TOKEN_TYPE_CONTROL, LLAMA_TOKEN_TYPE_CONTROL, LLAMA_TOKEN_TYPE_UNKNOWN
        ] + byteTokens.map { _ in LLAMA_TOKEN_TYPE_BYTE }
        let cStrings = tokens.map { strdup($0) }
        defer { cStrings.forEach { free($0) } }
        var tokenPointers = cStrings.map { UnsafePointer($0) }

        gguf_set_val_str(file, "tokenizer.ggml.model", "llama")
        gguf_set_arr_str(file, "tokenizer.ggml.tokens", &tokenPointers, tokens.count)
        gguf_set_arr_data(
            file, "tokenizer.ggml.scores", GGUF_TYPE_FLOAT32, [Float](repeating: 0, count: tokens.count), tokens.count
        )
        gguf_set_arr_data(
            file, "tokenizer.ggml.token_type", GGUF_TYPE_INT32, types.map { Int32($0.rawValue) }, tokens.count
        )
        gguf_set_val_u32(file, "tokenizer.ggml.bos_token_id", startTokenID)
        gguf_set_val_u32(file, "tokenizer.ggml.eos_token_id", endTokenID)
        gguf_set_val_u32(file, "tokenizer.ggml.unknown_token_id", unknownTokenID)
    }

    private func write(to url: URL, _ fill: (OpaquePointer, TensorWriter) -> Void) throws {
        let parameters = ggml_init_params(mem_size: 1 << 20, mem_buffer: nil, no_alloc: false)
        guard let file = gguf_init_empty(), let memory = ggml_init(parameters) else {
            throw CocoaError(.fileWriteUnknown)
        }
        defer {
            gguf_free(file)
            ggml_free(memory)
        }

        fill(file, TensorWriter(file: file, memory: memory))
        guard gguf_write_to_file(file, url.path, false) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

private struct TensorWriter {
    let file: OpaquePointer
    let memory: OpaquePointer

    func add(_ name: String, _ shape: [Int64], value: (Int) -> Float) {
        guard let tensor = ggml_new_tensor(memory, GGML_TYPE_F32, Int32(shape.count), shape) else { return }
        ggml_set_name(tensor, name)
        let count = Int(ggml_nelements(tensor))
        let values = tensor.pointee.data.bindMemory(to: Float.self, capacity: count)
        for index in 0..<count {
            values[index] = value(index)
        }
        gguf_add_tensor(file, tensor)
    }
}
