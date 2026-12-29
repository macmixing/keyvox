# KeyVoxVoiceActivity Binary Artifact Provenance

## whisper.xcframework

`whisper.xcframework` is built from the official `ggml-org/whisper.cpp` release source by `build-whisper-xcframework.sh`, with the patches described below.

- Upstream repository: <https://github.com/ggml-org/whisper.cpp>
- Release tag: `b5130`
- Source commit: `927cfce34f31707e17f2bff35c349632fb9e2c3a`
- License: MIT

## Why This Artifact Is Built Here

The upstream release framework embeds ggml's Metal kernels as source. ggml creates its Metal device when a process first touches whisper.cpp, including a CPU-only voice activity detector, and compiles that source then. A new process with empty caches spent 12 to 25 seconds there on the iPhones measured, and the Transcription AU keeps its caches apart from the containing app's.

This build compiles the kernels ahead of time into `default.metallib`, plus `ggml-tensor.metallib` for GPUs with the Metal tensor API, and places them in each framework's resources, where ggml loads them instead of compiling source. As in ggml's own precompiled build, the bfloat16 kernels are left out: ggml enables them only when it compiles source at runtime on a GPU that supports them, and whisper.cpp at this release creates no bfloat16 tensors. Every other build option matches the upstream release script. The script also keeps the work directory's path out of the binaries and their debug symbols.

## Patches

The script applies these patches from `Tools/Patches` to the release source. The portable build in `Tools/build-portable-whisper.sh` uses a different release and does not apply them.

- `whisper-metal-idle-residency.patch`: ggml starts a thread with its Metal device that keeps GPU memory resident for three minutes after the last GPU computation by requesting it again every 5 ms. Upstream, the thread keeps polling at that rate after the three minutes, until the process exits, even when the process only ran the CPU-only voice activity detector. The patch requests residency every 500 ms instead, and makes the thread wait once the three minutes have run out, until the next GPU computation wakes it. Shutdown wakes it from both waits, so it does not take up to an interval longer.
- `whisper-reuse-language-encode.patch`: with automatic language detection, `whisper_full_with_state` encodes the first window to detect the language and then encodes the same window again to transcribe it. The patch transcribes from the first result when the offset and audio context are the same.

## Retained Slices

- `ios-arm64`
- `ios-arm64_x86_64-simulator`
- `macos-arm64_x86_64`

## Rebuild Steps

```sh
Packages/KeyVoxVoiceActivity/Artifacts/build-whisper-xcframework.sh /tmp/keyvox-whisper-build
```

The script clones the release tag, checks that it still points at the source commit above, applies the patches, builds the three slices, and replaces `whisper.xcframework` next to it. The patches do not touch the Metal kernels, so `default.metallib` and `ggml-tensor.metallib` were kept as they were built for the first version of this framework.
