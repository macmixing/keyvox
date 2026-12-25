# KeyVoxLocalInference Binary Artifact Provenance

## llama.xcframework

`llama.xcframework` is the official `ggml-org/llama.cpp` Apple XCFramework release artifact, with the Apple silicon Mac code rebuilt from the same release source by `build-llama-xcframework.sh`.

- Upstream repository: <https://github.com/ggml-org/llama.cpp>
- Release tag: `b9093`
- Source commit: `1e5ad35d560b90a8ac447d149c8f8447ae1fcaa0`
- Downloaded asset: `llama-b9093-xcframework.zip`
- Asset URL: <https://github.com/ggml-org/llama.cpp/releases/download/b9093/llama-b9093-xcframework.zip>
- License: MIT

## Why This Artifact Is Vendored

KeyVox uses this framework through `KeyVoxLocalInference` for local Vibes rewrite inference. The `b9093` artifact includes the Metal backend needed for Mac Vibes GPU offload. The Swift runtime gates GPU layer offload to macOS 15 and newer; older macOS releases and all iOS builds intentionally stay CPU-only.

## Retained Slices

The upstream release zip includes additional Apple platforms. KeyVox trims the vendored artifact to the platform surface used by this package:

- `ios-arm64`
- `ios-arm64_x86_64-simulator`
- `macos-arm64_x86_64`

The `ggml-metal.h` header is expected in each retained slice, and the macOS binary is expected to expose Metal backend symbols.

## The Patched Mac Part

The Apple silicon code in `macos-arm64_x86_64` is built from the `b9093` source with `exact-small-batches.patch` applied. The iPhone, simulator, and Intel Mac code, and every header, are the official release's.

ggml multiplies a batch of 2 to 8 tokens with other GPU kernels than a single token, and those round differently. Drafted Vibes rewrites sometimes have to read part of a reply again with the exact numbers one token at a time gives, which was slow because it had to be done one token at a time.

The patch adds a switch, off by default, that makes ggml use the single-token kernels for those batches too. Up to eight tokens then give the same numbers in one pass, in about half the time. The switch only affects work started from the thread that sets it, so a rewrite in another model is untouched. It adds 24 lines and changes one, all inside `ggml/src/ggml-metal`, and is found at run time as `ggml_backend_metal_set_exact_small_batches` through `ggml_backend_reg_get_proc_address`. No public header changes.

`ExactSmallBatches` looks the switch up. When a library does not have it, tokens are read one at a time and the text stays the same.

## Rebuild Steps

The build needs Xcode and CMake 3.28 or newer.

```sh
Packages/KeyVoxLocalInference/Artifacts/build-llama-xcframework.sh /tmp/keyvox-llama-build
```

The script downloads the release asset and checks its SHA-256, confirms that the vendored iPhone and simulator frameworks are the official ones, clones the release tag and checks that it still points at the source commit above, applies the patch, builds with the release script's Mac options, joins the Apple silicon code with the official Intel code, and replaces `macos-arm64_x86_64` next to it. It stops if the patch does not apply.

To move to a newer release, first trim its official asset to the retained slices as below, then update the tag, commit, and SHA-256 in the script, and refresh the patch if it no longer applies.

## Going Back To The Official Library

The Swift code works with the unmodified library, so replacing the artifact is enough:

```sh
curl -L https://github.com/ggml-org/llama.cpp/releases/download/b9093/llama-b9093-xcframework.zip -o /tmp/llama-b9093-xcframework.zip
unzip -q /tmp/llama-b9093-xcframework.zip -d /tmp/llama-b9093-xcframework

xcodebuild -create-xcframework \
  -framework /tmp/llama-b9093-xcframework/build-apple/llama.xcframework/ios-arm64/llama.framework \
  -framework /tmp/llama-b9093-xcframework/build-apple/llama.xcframework/ios-arm64_x86_64-simulator/llama.framework \
  -framework /tmp/llama-b9093-xcframework/build-apple/llama.xcframework/macos-arm64_x86_64/llama.framework \
  -output /tmp/keyvox-llama-b9093-trimmed.xcframework

rm -rf Packages/KeyVoxLocalInference/Artifacts/llama.xcframework
ditto /tmp/keyvox-llama-b9093-trimmed.xcframework Packages/KeyVoxLocalInference/Artifacts/llama.xcframework
```

## Validation Notes

On macOS 15 and newer, the Mac live inference proof for this artifact should report a Metal backend similar to:

```text
gpu-offload mode=automatic supported=true action=attempt layers=-1 devices=count=3 [0:MTL0:Apple M2,1:BLAS:Accelerate,2:CPU:Apple M2]
gpu-offload mode=automatic backend=gpu layers=-1
```

On older macOS releases, the runtime should instead log CPU fallback before enumerating Metal devices. If a macOS 15+ log shows no `MTL` device, the vendored artifact or llama backend initialization path is wrong.
