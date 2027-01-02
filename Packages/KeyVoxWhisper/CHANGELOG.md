# Changelog

All notable changes to `KeyVoxWhisper` will be documented in this file.

The format loosely follows Keep a Changelog and the package uses semantic versioning for internal runtime tracking within the KeyVox monorepo.

---

## [1.3.0] - 2027-01-01

Clients can ask how well other wordings fit the recording of the last transcription.

### Includes

- Added `Whisper.fits(of:in:maximumStepCount:)`, which compares `WhisperWording` values with the words heard in their place and returns the difference in log probability and how likely the words heard were.
- Added `WhisperParams.keepsRecording` and `WhisperTranscriptionResult.recording`, which stands for the audio the model holds until its next transcription starts.
- Kept the likeliest tokens of every decoder step of such a transcription, so most wordings are compared without running the decoder again. Keeping them takes hardly any time beside the step itself, and they are freed with the recording.
- Compared the most promising of the others, as many as the steps asked for are enough for. They are compared from the last to the first, so that the decoder need not go through the words before them again, and each only until it falls below the least difference asked for or behind another wording for the same words. `WhisperWording.minimumLead` leaves out those with too little promise, `WhisperWording.advantage` adds what else speaks for a wording to that order, and steps that are left over still rule others out.
- Cut wordings into tokens in the order of the model's vocabulary, which is how the model writes them.
- Left out words from a part of the audio the model no longer holds.

### Notes

- `1.3.0` tracks comparing wordings with the recording. Transcriptions are unchanged.

---

## [1.2.1] - 2026-11-11

Whisper error messages are now translatable on Apple platforms.

### Includes

- Made the Whisper error descriptions translatable through a package string catalog.
- Read translations through `KeyVoxWhisperLocalization.bundle`, which uses the package bundle on Apple platforms and the English text written in code elsewhere, so portable clients never require the resource bundle at runtime.
- Added Latin American Spanish (`es-419`) beside Spain Spanish (`es`), using Latin American wording where it differs.
- Added Canadian French (`fr-CA`) beside France French (`fr`); the wording reads the same in both.

### Notes

- `1.2.1` tracks translatable error messages.

---

## [1.2.0] - 2026-09-12

Whisper now supports portable runtime initialization and optional external encoder acceleration.

### Includes

- Added an external encoder configuration and compute policy for clients that provide platform-specific acceleration.
- Added CPU initialization fallback so transcription remains available when an optional accelerator cannot be prepared.
- Serialized inference ownership and retained immutable request parameters for the lifetime of each transcription request.
- Preserved the fixed language declared by a model instead of allowing request defaults to replace it during inference.
- Added explicit parameter snapshots and model-language handling shared by native and portable runtimes.

### Notes

- `1.2.0` adds backward-compatible portable and accelerated inference capabilities while retaining the existing Apple runtime defaults.

---

## [1.1.0] - 2026-07-27

Complete language identifiers and bundled voice-activity detection for shared Whisper clients.

### Includes

- Expanded `WhisperLanguage` from Auto Detect and English to the complete language set recognized by the pinned `whisper.cpp` runtime.
- Added iterable language metadata so shared clients can derive model-specific language catalogs without maintaining duplicate platform lists.
- Preserved the existing Auto Detect default and raw language-code mapping used by Whisper transcription parameters.
- Bundled the official Silero `v5.1.2` voice-activity model used by the pinned `whisper.cpp` runtime so clients do not require a separate model download.
- Added a package-owned voice-activity detector that exposes frame probabilities and detected speech ranges without coupling clients directly to the upstream C API.
- Added configurable speech probability, minimum speech duration, minimum silence duration, and speech-padding inputs for conservative whole-capture analysis.

### Notes

- `1.1.0` bumps the tracked minor runtime version for `KeyVoxWhisper` to cover reusable explicit-language selection and bundled voice-activity detection.

---

## [1.0.1] - 2026-07-16

Updates the bundled `whisper.cpp` runtime to prevent the ends of dictations from being skipped when less than one second of audio remains after the final decoded segment.

### Changed

- Updated the pinned `whisper.cpp` XCFramework from `v1.7.5` to `v1.7.6`.
- Adopted the upstream decoder fix that reduces the unprocessed end-of-audio threshold from one second to 100 milliseconds.

## [1.0.0] - 2026-03-30

Baseline tracked release of the KeyVox Whisper runtime wrapper package.

This entry establishes the first explicit package version for `KeyVoxWhisper` and marks the current Whisper bridge behavior as the starting point for future package-level release tracking inside the monorepo.

### Includes

- A package-owned Swift wrapper around the pinned `whisper.cpp` XCFramework runtime used by KeyVox.
- Shared transcription entry points through `Whisper`, along with package-owned parameter mapping, transcription result models, language handling, and runtime error surfaces.
- Compatibility-layer ownership for upstream `whisper.cpp` naming or C API drift so those adjustments remain isolated inside the package.
- Explicit upstream binary pinning through `Package.swift`, including the current release URL and checksum used by the monorepo.
- Package regression coverage for wrapper behavior, parameter compatibility, and core transcription expectations.

### Notes

- `1.0.0` is the baseline release-tracking point for `KeyVoxWhisper`; this changelog does not attempt to backfill earlier internal wrapper history prior to formal package versioning.
- Future entries should focus on meaningful runtime, compatibility, pinning, and wrapper-behavior changes that affect the shipped Whisper layer.
