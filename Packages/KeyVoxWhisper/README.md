# KeyVoxWhisper

`KeyVoxWhisper` is KeyVox's local Swift wrapper around a [`whisper.cpp`](https://github.com/ggml-org/whisper.cpp) XCFramework built from an official release's source with a few patches.

## Why This Package Exists

- Provides a project-owned Swift API for transcription (`Whisper`, `WhisperParams`, `Segment`).
- Avoids dependence on stale third-party wrappers.
- Centralizes compatibility fixes when upstream C API names evolve.
- Keeps app-side integration clean (`import KeyVoxWhisper`).

## Design Goals

- Thin wrapper: minimal logic on top of `whisper.cpp`.
- Stable app interface: isolate native API drift inside this package.
- Explicit pinning: the release tag and source commit in `../KeyVoxVoiceActivity/Artifacts/build-whisper-xcframework.sh`.
- Local-first: no cloud transcription dependency at runtime.

## Package Layout

- `Package.swift`: wrapper target config; the `whisper.cpp` binary target lives in `KeyVoxVoiceActivity`.
- `Sources/KeyVoxWhisper/Whisper.swift`: context lifecycle + transcription calls.
- `Sources/KeyVoxWhisper/WhisperParams.swift`: decode params bridge + compatibility aliases.
- `Sources/KeyVoxWhisper/Segment.swift`: segment output model.
- `Sources/KeyVoxWhisper/Wordings/`: compares other wordings with the recording of the last transcription.
- `Sources/KeyVoxWhisper/WhisperLanguage.swift`: language enum.
- `Sources/KeyVoxWhisper/WhisperError.swift`: wrapper errors with translatable descriptions.
- `Sources/KeyVoxWhisper/KeyVoxWhisperLocalization.swift`: bundle used for translations; the package bundle on Apple platforms and the English text written in code elsewhere, so portable hosts never need the resource bundle at runtime.
- `Sources/KeyVoxWhisper/Resources/Localizable.xcstrings`: translations of the error descriptions.

## Comparing wordings

`Whisper.fits(of:in:maximumStepCount:)` tells how well other wordings fit the
recording of a transcription, as the log probability of each wording less that
of the words heard in its place, and how likely those were. It needs the `recording` of the transcription's
result, which is there when `WhisperParams.keepsRecording` was set, and returns nil for everything once the model has started another transcription. The
model only holds the last stretch of audio it encoded, so words from an earlier
one cannot be compared. Comparing never changes the transcription.

While it transcribes with `keepsRecording`, the decoder's likeliest tokens are
kept for every step. They settle most wordings without running it again, and are
freed with the last copy of `recording`. The others take decoder steps, the most
promising wording first, up to `maximumStepCount`.

## Updating whisper.cpp

1. Update the release tag and source commit in `../KeyVoxVoiceActivity/Artifacts/build-whisper-xcframework.sh`, and the provenance in `../KeyVoxVoiceActivity/Artifacts/README.md`.
2. Check that the patches the script applies from `Tools/Patches` are still needed and still apply to the new source, and update the ones that changed.
3. Run the script to rebuild `../KeyVoxVoiceActivity/Artifacts/whisper.xcframework`.
4. Build KeyVox and run transcription regressions (including silence tests).
5. If upstream C field/function names changed, add compatibility mapping in this package rather than app code.

## Compatibility Policy

When possible, preserve the wrapper's Swift API even if upstream names change. Example: mapping old param names to new native fields in `WhisperParams.swift`.

## Compute selection

`Whisper(fromFileURL:computePolicy:)` defaults to `.automatic`. Outside Apple,
the native runtime can use its compiled accelerator backends and CPU fallback;
failed GPU context creation retries once with GPU disabled. A CPU-only native
build continues to work. The explicit `.gpuDisabled` choice prevents GPU use
without changing the model or decoding parameters.

Apple's existing iOS Metal restriction and macOS Ventura workaround remain in
place. GPU preference does not disable independent Core ML model acceleration.
Initialization fallback cannot recover from a driver crash or an error after
inference starts. The optional Android Vulkan backend still needs its documented
device workaround; this API does not establish universal GPU reliability or
select a backend by measured speed. See the
[Android performance record](../../Android/Docs/PERFORMANCE.md).
