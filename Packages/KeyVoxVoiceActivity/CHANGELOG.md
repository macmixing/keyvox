# Changelog

All notable changes to `KeyVoxVoiceActivity` will be documented in this file.

The format loosely follows Keep a Changelog and the package uses semantic versioning for shared voice-activity runtime tracking within the KeyVox monorepo.

---

## [1.2.2] - 2026-12-24

The Apple speech runtime now does far less work between dictations and goes quiet when it is not in use, and Whisper no longer encodes the first window twice when it detects the language. Speech detection takes less time and energy, with the same results.

### Includes

- Rebuilt `Artifacts/whisper.xcframework` from the same b5130 release source with two patches kept in `Tools/Patches`.
- Made ggml's GPU memory keep-alive thread renew its request every 500 ms instead of every 5 ms during its three-minute window. The memory stays resident, and shutdown still ends the thread at once.
- Made the same thread wait once its three-minute window has run out, until the next GPU computation wakes it. It used to poll until the process exited, even after only a voice activity detection.
- Made Whisper transcribe the first window from the encoder output that automatic language detection already produced, instead of encoding it again.
- Kept the build machine's paths out of the framework binaries and their debug symbols.
- Changed the default `threadCount` of `VoiceActivityDetector` from `4` to `1`. The model is small enough that extra threads spent more time coordinating than detecting; probabilities and speech segments are identical.

### Notes

- `1.2.2` is a patch-level runtime update and does not change the public `KeyVoxVoiceActivity` API. Transcripts, timestamps, detected languages, and speech probabilities are unchanged.
- `1.2.2` is a patch release because only a default value changes; the public `KeyVoxVoiceActivity` API is unchanged. The Android engine passes its existing thread count explicitly and keeps its current behavior.

---

## [1.2.1] - 2026-12-04

Speech detection now picks up softer speech.

### Includes

- Lowered the standard speech threshold from `0.5` to `0.38`, keeping the 100 ms minimum speech and silence durations and the 30 ms speech padding.

### Notes

- `1.2.1` is a patch release because only the standard threshold value changes; the public `KeyVoxVoiceActivity` API is unchanged.

---

## [1.2.0] - 2026-11-23

A new live detector follows speech in audio as it is captured, so recording indicators can react to a voice instead of loudness.

### Includes

- Added `LiveVoiceActivityDetector`, which reads live 16 kHz mono audio one Silero window at a time, keeps the model's memory between windows, and reports the latest speech probability.
- Ran the live detector on one CPU thread with a `reset()` that clears the model's memory and any partial window between captures.
- Shared the bundled Silero model location between `VoiceActivityDetector` and `LiveVoiceActivityDetector`.
- Limited whisper.cpp's console output to warnings and errors for the process once a live detector is created, since each window's detection pass logs informational lines.
- Built the live detector only with the Apple whisper.cpp runtime, which provides the streaming detection calls it needs; the Android runtime builds the package without it.

### Notes

- `1.2.0` is a minor release because it adds the public `LiveVoiceActivityDetector` API; the existing `VoiceActivityDetector` API is unchanged.

---

## [1.1.2] - 2026-11-21

The Apple speech runtime now loads its Metal kernels prebuilt instead of compiling them in each new process.

### Includes

- Replaced the downloaded upstream b5130 Apple XCFramework with one built from the same release source by `Artifacts/build-whisper-xcframework.sh`, vendored in `Artifacts/whisper.xcframework`.
- Compiled the Metal kernels ahead of time into `default.metallib` and `ggml-tensor.metallib` inside each framework slice, so a new process with empty caches no longer compiles the kernel source on its first whisper.cpp use, including the CPU-only voice activity detector.
- Left out the bfloat16 kernels, as ggml's own precompiled build does; whisper.cpp at this release creates no bfloat16 tensors.
- Kept every other upstream build option and the `ios-arm64`, `ios-arm64_x86_64-simulator`, and `macos-arm64_x86_64` slices.

### Notes

- `1.1.2` is a patch-level runtime packaging change and does not change the public `KeyVoxVoiceActivity` API.

---

## [1.1.1] - 2026-09-18

The Apple speech runtime now uses the upstream Whisper.cpp v1.9.4 engine.

### Includes

- Updated the bundled Apple Whisper XCFramework from v1.7.6 to upstream build b5130 for v1.9.4.
- Included upstream timestamp parsing and runtime corrections while preserving the existing package API and supported Apple platforms.

### Notes

- `1.1.1` is a patch-level dependency update and does not change the public `KeyVoxVoiceActivity` API.

---

## [1.1.0] - 2026-09-12

The shared speech runtime now supports portable Whisper and voice-activity consumers.

### Includes

- Added a portable C bridge for the speech runtime used by non-Apple builds.
- Kept the existing bundled Whisper binary conditional to Apple platforms while exposing the same `KeyVoxSpeechRuntime` product to portable clients.
- Preserved package ownership of the Silero voice-activity resources and documented their bundled license alongside the portable runtime.

### Notes

- `1.1.0` extends the existing shared voice-activity runtime to portable platform builds without changing Apple VAD behavior.

---

## [1.0.0] - 2026-08-22

Provider-neutral Silero voice activity detection shared by KeyVox transcription models.

### Includes

- Added package-owned Silero model resources, voice activity analysis types, detector lifecycle, and shared detection configuration.
- Exposed the underlying speech runtime from the same package so Whisper and voice activity detection consume one binary target with one owner.
- Enabled both Whisper and Parakeet integrations to use the same VAD implementation and thresholds without either model owning shared speech detection.
- Added regression coverage confirming that silent audio produces no detected speech segments.

### Notes

- `1.0.0` establishes `KeyVoxVoiceActivity` as the single owner of shared voice activity detection for transcription models.
