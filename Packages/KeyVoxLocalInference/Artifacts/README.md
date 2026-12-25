# KeyVoxLocalInference Binary Artifact Provenance

## llama.xcframework

`llama.xcframework` is vendored from the official `ggml-org/llama.cpp` Apple XCFramework release artifact. Its arm64 device binaries are rebuilt from the same release's source with the patch in `llama-patches`.

- Upstream repository: <https://github.com/ggml-org/llama.cpp>
- Release tag: `b9093`
- Source commit: `1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0`
- Downloaded asset: `llama-b9093-xcframework.zip`
- Asset URL: <https://github.com/ggml-org/llama.cpp/releases/download/b9093/llama-b9093-xcframework.zip>
- Asset SHA-256: `ef41d89b96bf878a5f908b0b859685f642ba502c3398a1da61c39a50b7580833`
- License: MIT

## Why This Artifact Is Vendored

KeyVox uses this framework through `KeyVoxLocalInference` for local Vibes rewrite inference. The `b9093` artifact includes the Metal backend needed for Mac Vibes GPU offload. The Swift runtime gates GPU layer offload to macOS 15 and newer; older macOS releases and all iOS builds intentionally stay CPU-only.

## Why The arm64 Binaries Are Rebuilt

The iPhone, iPad, and Apple silicon Mac binaries are rebuilt for faster CPU rewrites with the same output as the released `ios-arm64` binary. The simulator binary and the Intel half of the macOS binary stay as released.

The upstream release script configures arm64 and x86_64 together for macOS, so ggml cannot tell the architecture and compiles portable C kernels there. `build-llama-arm64.sh` configures each platform for arm64 alone, with the instruction set of the released `ios-arm64` binary.

`llama-patches/keyvox-cpu-kernels.patch` adds two matrix routines to ggml's CPU backend:

- `keyvox-quantized.cpp` multiplies Q5_0, Q8_0, Q4_K, and Q6_K weights with dotprod instructions, for up to 31 tokens decoded together. It checks for dotprod at run time. A12 does not have it and keeps ggml's NEON loops.
- `keyvox-accelerate.cpp` handles 32 tokens or more, which is how prompts are read. It makes the same Accelerate call as ggml-blas on a tile of rows at a time instead of expanding a whole matrix to floats. The patch turns off the ggml-blas path it replaces.

Both keep ggml's order of additions, because the rewrite picks the highest-scoring token and a difference in the last bit can change a word. ggml's own dotprod kernels add in another order, so they stay off. `LlamaMatrixRoundingTests` compares the results with checksums from the released `ios-arm64` binary. If an engine update fails it, the Vibes adapters need to be validated again on the new engine.

## Retained Slices

The upstream release zip includes additional Apple platforms. KeyVox trims the vendored artifact to the platform surface used by this package:

- `ios-arm64`
- `ios-arm64_x86_64-simulator`
- `macos-arm64_x86_64`

The `ggml-metal.h` header is expected in each retained slice, and the macOS binary is expected to expose Metal backend symbols.

## Rebuild Steps

```sh
curl -L https://github.com/ggml-org/llama.cpp/releases/download/b9093/llama-b9093-xcframework.zip -o /tmp/llama-b9093-xcframework.zip
echo "ef41d89b96bf878a5f908b0b859685f642ba502c3398a1da61c39a50b7580833  /tmp/llama-b9093-xcframework.zip" | shasum -a 256 -c
unzip -q /tmp/llama-b9093-xcframework.zip -d /tmp/llama-b9093-xcframework

xcodebuild -create-xcframework \
  -framework /tmp/llama-b9093-xcframework/build-apple/llama.xcframework/ios-arm64/llama.framework \
  -framework /tmp/llama-b9093-xcframework/build-apple/llama.xcframework/ios-arm64_x86_64-simulator/llama.framework \
  -framework /tmp/llama-b9093-xcframework/build-apple/llama.xcframework/macos-arm64_x86_64/llama.framework \
  -output /tmp/keyvox-llama-b9093-trimmed.xcframework

ditto /tmp/keyvox-llama-b9093-trimmed.xcframework Packages/KeyVoxLocalInference/Artifacts/llama.xcframework

Packages/KeyVoxLocalInference/Artifacts/build-llama-arm64.sh /tmp/keyvox-llama-build
```

The script needs Xcode and CMake. It clones the release tag, checks that it still points at the source commit above, applies the patches in `llama-patches`, and replaces the two arm64 binaries and their dSYMs.

## Validation Notes

On macOS 15 and newer, the Mac live inference proof for this artifact should report a Metal backend similar to:

```text
gpu-offload mode=automatic supported=true action=attempt layers=-1 devices=count=3 [0:MTL0:Apple M2,1:BLAS:Accelerate,2:CPU:Apple M2]
gpu-offload mode=automatic backend=gpu layers=-1
```

On older macOS releases, the runtime should instead log CPU fallback before enumerating Metal devices. If a macOS 15+ log shows no `MTL` device, the vendored artifact or llama backend initialization path is wrong.
