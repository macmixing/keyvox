import Foundation
@preconcurrency import llama
/// Plain engine session with the app's own parameters.
final class Raw {
    let model: OpaquePointer, ctx: OpaquePointer, vocab: OpaquePointer; var adapter: OpaquePointer?
    init(model path: String, adapter adapterPath: String?, nCtx: UInt32 = 32768, ub: UInt32 = 512, fa: llama_flash_attn_type = LLAMA_FLASH_ATTN_TYPE_AUTO, threads: Int32 = 2, check: Bool = true) {
        ggml_backend_load_all()
        var mp = llama_model_default_params(); mp.n_gpu_layers = -1; mp.check_tensors = check; mp.use_extra_bufts = false; mp.no_host = false
        model = llama_model_load_from_file(path, mp)!
        var cp = llama_context_default_params(); cp.n_ctx = nCtx; cp.n_batch = 512; cp.n_ubatch = ub; cp.n_threads = threads; cp.n_threads_batch = threads; cp.offload_kqv = true; cp.op_offload = true; cp.flash_attn_type = fa
        ctx = llama_init_from_model(model, cp)!; vocab = llama_model_get_vocab(model)
        if let adapterPath { adapter = llama_adapter_lora_init(model, adapterPath)
            var a: [OpaquePointer?] = [adapter]; var s: [Float] = [1]; llama_set_adapters_lora(ctx, &a, 1, &s) }
    }
    deinit { if let adapter { llama_set_adapters_lora(ctx, nil, 0, nil); llama_adapter_lora_free(adapter) }; llama_free(ctx); llama_model_free(model) }
    func tokens(_ s: String, special: Bool = true) -> [llama_token] {
        var t = [llama_token](repeating: 0, count: s.utf8.count + 8)
        let n = llama_tokenize(vocab, s, Int32(s.utf8.count), &t, Int32(t.count), false, special); return Array(t.prefix(Int(n)))
    }
    func prompt(_ system: String, _ user: String) -> [llama_token] {
        tokens("<|im_start|>system\n\(system)<|im_end|>\n<|im_start|>user\n\(user)<|im_end|>\n<|im_start|>assistant\n")
    }
    func decode(_ t: [llama_token], at p: Int32, logitsFrom: Int) {
        var b = llama_batch_init(Int32(t.count), 0, 1); defer { llama_batch_free(b) }
        b.n_tokens = Int32(t.count)
        for i in t.indices { b.token[i] = t[i]; b.pos[i] = p + Int32(i); b.n_seq_id[i] = 1; b.seq_id[i]?[0] = 0; b.logits[i] = i >= logitsFrom ? 1 : 0 }
        let s = llama_decode(ctx, b); precondition(s == 0, "decode \(s)")
    }
    func forget(_ p: Int32) { llama_memory_seq_rm(llama_get_memory(ctx), 0, p, -1) }
    func clear() { llama_memory_clear(llama_get_memory(ctx), true) }
    func row(_ i: Int32) -> [Float] { let p = llama_get_logits_ith(ctx, i)!; return Array(UnsafeBufferPointer(start: p, count: Int(llama_vocab_n_tokens(vocab)))) }
}
