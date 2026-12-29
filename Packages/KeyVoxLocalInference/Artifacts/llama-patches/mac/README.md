# llama.cpp Patch For Apple Silicon Macs

`build-llama-mac.sh` builds the Apple silicon code of the `macos-arm64_x86_64` binary in `llama.xcframework` from the llama.cpp `b9093` release source with the patch in this folder. It takes the Intel code from the official release and does not touch the other parts of the framework.

- Source commit: `1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0`
- Official release asset, which the Intel code comes from: `llama-b9093-xcframework.zip`, SHA-256 `ef41d89b96bf878a5f908b0b859685f642ba502c3398a1da61c39a50b7580833`

## Single-Token Kernels

ggml reads several tokens with other GPU kernels than a single token, and those round differently. `single-token-kernels.patch` adds a switch that makes it use the single-token kernels for every token of a pass:

```c
void ggml_backend_metal_set_single_token_kernels(bool enabled);
```

While it is on, every token gets exactly the scores it gets when tokens are read one at a time, as long as two limits are kept. `SingleTokenKernels` in the Swift package keeps them:

- A pass has at most 32 tokens. Attention has scratch memory for that many, and larger passes keep their usual attention kernel.
- A pass does not cross a multiple of 2048 tokens in memory. Attention adds up its history in another order past 2048 tokens and again past 4096, and a pass uses one order for all its tokens.

The switch is off by default, which keeps the released behavior for every pass. It belongs to the calling thread and applies to the graphs computed from it, so turn it on and off around the decode call on the same thread. It does not change how much memory a graph reserves. It is not in the public headers. Look it up with `LlamaBackendFunction` on the `MTL` backend, which returns nil for a binary without the patch. A direct ggml call can reach whisper's copy of ggml in the apps, which does not have it.

## Rebuild

```sh
Packages/KeyVoxLocalInference/Artifacts/build-llama-mac.sh /tmp/keyvox-llama-mac-build
```

The script needs an Apple silicon Mac with Xcode and CMake. It downloads the release asset and checks its SHA-256, clones the release tag and checks that it still points at the source commit above, applies the patch, builds with the release script's options, and replaces the Mac binary and its dSYM. Private symbol names stay in the dSYM and are stripped from the Apple silicon code.
