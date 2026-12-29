# llama.cpp Patches For iPhone And iPad

`build-llama-ios.sh` builds the `ios-arm64` binary of `llama.xcframework` from the llama.cpp `b9093` release source with the patches in this folder. The simulator and macOS parts of the framework are not touched.

- Source commit: `1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0`
- Official release asset, which the headers and module map come from: `llama-b9093-xcframework.zip`, SHA-256 `ef41d89b96bf878a5f908b0b859685f642ba502c3398a1da61c39a50b7580833`

## CPU Kernels

`keyvox-cpu-kernels.patch` makes CPU rewrites faster and keeps the output of the released `ios-arm64` binary. It adds two matrix routines to ggml's CPU backend:

- `keyvox-quantized.cpp` multiplies Q5_0, Q8_0, Q4_K, and Q6_K weights with dotprod instructions, for up to 31 tokens decoded together. It checks for dotprod at run time. A12 does not have it and keeps ggml's NEON loops.
- `keyvox-accelerate.cpp` handles 32 tokens or more, which is how prompts are read. It makes the same Accelerate call as ggml-blas on a tile of rows at a time instead of expanding a whole matrix to floats. The patch turns off the ggml-blas path it replaces. Weights whose row count is not a multiple of 32 stay with ggml-blas, because Accelerate can round those differently when they are split.

The rewrite picks the highest-scoring token, so a difference in the last bit can change a word. Both routines therefore keep ggml's order of additions. ggml's own dotprod kernels add in another order, so the build leaves them off.

## Exact Small Batches

A token decoded in a batch does not always get quite the same scores as one decoded alone. ggml adds up adapter products in another order from four tokens on. With more than 256 tokens in memory, it also splits the attention history between threads for a single token, but not for a batch. This function makes small batches follow the single token in both places:

```c
void ggml_backend_cpu_set_exact_small_batches(bool exact);
```

While it is on, every token in a batch of up to 31 gets exactly the scores it gets when tokens are decoded one at a time. Turn it off for larger batches: it does not make them exact, but it can change them where only a few of their tokens are scored. It is off by default, which keeps the released binary's scores for every batch size.

The setting belongs to the calling thread and applies to the graphs computed from it, so turn it on and off around the decode call on the same thread. The context needs the same number of threads for batches as for single tokens (`n_threads_batch` and `n_threads`), because the attention split depends on it. It is not in the public headers. Look it up with `LlamaBackendFunction` on the `CPU` backend, which returns nil for a binary without the patch. A direct ggml call can reach whisper's copy of ggml in the apps, which does not have it.

## Rebuild

```sh
Packages/KeyVoxLocalInference/Artifacts/build-llama-ios.sh /tmp/keyvox-llama-ios-build
```

The script needs an Apple silicon Mac with Xcode and CMake. It clones the release tag, checks that it still points at the source commit above, applies the patches, and replaces the iPhone binary and its dSYM. Private symbol names stay in the dSYM and are stripped from the binary.

It ends with `check-llama-ios-rounding.sh`, which runs `LlamaMatrixRoundingTests` and `LlamaAttentionRoundingTests` against the new binary on the Mac. The matrix tests compare products with checksums from the released binary, and both compare small batches with single tokens. If the checksums fail after an engine update, the new engine rounds differently and the Vibes adapters need to be validated again on it.
