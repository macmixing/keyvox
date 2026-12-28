# Changelog

All notable changes to `KeyVoxTTS` will be documented in this file.

The format loosely follows Keep a Changelog and the package uses semantic versioning for internal runtime tracking within the KeyVox monorepo.

---

## [3.0.0] - 2026-12-28

Speak no longer writes a copy of its speech engine to storage every time it loads, and it loads and starts speaking sooner with less memory.

### Includes

- Ran the speech transformer on the CPU from the installed weights, which are read in place, instead of through Core ML's GPU engine, which wrote a copy of them to storage on every load.
- Used one set of transformer weights for the voice and text prefill and for generation; `cond_step` is no longer loaded.
- Took `cond_step` out of `PocketTTSModelSource.engineFiles`, so the engine download is 404 MB instead of 670 MB.
- Read a voice or a text in one pass instead of one token at a time.
- Ran the Mimi decoder on the CPU, so loading it writes no copy either.
- Loaded one model set for every compute mode.

### Notes

- The speech keeps the same weights and precision.
- The major version marks the removal of `loadsBackgroundSafeModels` from the `KeyVoxPocketTTSRuntime` initializer.

---

## [2.0.0] - 2026-12-06

KeyVox Speak can now run its speech engine in another process and start speaking sooner, and Speak voices can be made from a recording with the same engine version the app runs.

### Includes

- Added a runtime option that leaves out the background-safe model set, for a process that keeps the GPU in the background.
- Loaded the model sets, constants, and the initial decoder state at the same time, and shared one load between callers that prepare at once.
- Added `warmUp(voice:)`, which loads the models and the voice and runs a few throwaway frames so the first request skips that work.
- Added a starting chunk index to streaming synthesis, so a request cut off partway can resume from the chunk it had not finished.
- Added `KeyVoxTTSChunkCompute` on each audio frame: what the frame's chunk has cost to compute so far, the most a later chunk can ask for before its first audio, and the most audio the request can still generate.
- Planned the chunks while the voice prefills, instead of before it.
- Added `PocketTTSModelSource`, which names the repository and revision the engine comes from, the engine files and the voice encoder files with their SHA-256 values and sizes, the size of each voice prompt frame, the longest voice prompt the engine accepts, and the download URL of each file.
- Added `PocketTTSModelFile`, one file of that list.
- Added `KeyVoxVoiceSource`, which names the repository and revision the voices KeyVox makes itself come from, the directory of their voice prompts, and the download URL of each file.
- Added the Keaton and Violet voices to `KeyVoxTTSVoice`.
- Added the `anna`, `caro_davy`, `charles`, `george`, `jane`, `mary`, `michael`, and `paul` voices to `KeyVoxTTSVoice`.
- Removed the `cosette` and `jean` voices from `KeyVoxTTSVoice`.
- Added `playbackGainDecibels` to `KeyVoxTTSVoice`, which streaming synthesis applies to each voice's speech so every voice plays at the same loudness, -23 LUFS; a caller can give another gain.

### Notes

- `2.0.0` adds the public runtime option, warm-up, starting chunk index, per-frame compute report, the public model source, the public source of the voices KeyVox makes itself, the Keaton voice and eight more voices, and per-voice playback gain.
- The major version marks the removal of the `cosette` and `jean` voices from `KeyVoxTTSVoice`.

---

## [1.1.1] - 2026-11-11

Speech engine error messages are now translatable on Apple platforms.

### Includes

- Made every PocketTTS error message translatable through a package string catalog, with technical names, file names, and counts passed in as values.
- Added Latin American Spanish (`es-419`) beside Spain Spanish (`es`), using Latin American wording where it differs.
- Added Canadian French (`fr-CA`) beside France French (`fr`); the wording reads the same in both.

### Notes

- `1.1.1` tracks translatable error messages.

---

## [1.1.0] - 2026-09-12

KeyVox Speak chunk planning now uses shared linguistic analysis without depending on dictation settings.

### Includes

- Added analyzer injection to the PocketTTS runtime so clients can use the appropriate native or portable linguistic provider.
- Moved sentence, role, name, and word-boundary analysis behind the shared linguistic package while preserving existing chunk-size and synthesis behavior.
- Defined English as a capability of the currently bundled PocketTTS model and used that model-owned language for routing.
- Kept Speak language selection independent from the user’s dictation language preference.

### Notes

- `1.1.0` adds backward-compatible portable analysis for the current English-only Speak model.

---

## [1.0.3] - 2026-08-27

### Fixed

- PocketTTS now speaks grouped thousands, millions, and billions as complete numbers instead of reading their digits or punctuation separately.
- PocketTTS now expands lowercase compact thousands such as `8k` and `3.8k`, including dollar-prefixed uppercase and decimal amounts.
- PocketTTS now speaks bare uppercase compact values such as `4K` and `8K` as `four kay` and `eight kay` for resolution-style usage.
- PocketTTS now speaks decimal dollar amounts with explicit dollar and cent units, including singular, zero, hundred-dollar, and large grouped values.

---

## [1.0.2] - 2026-05-31

### Fixed

- PocketTTS now speaks `/` as `slash`, `\` as `backslash`, `+` as `plus`, and `=` as `equals` during text normalization.
- PocketTTS now speaks attached negative numbers such as `-5`, `-42`, and `-3.14` as negative values.
- PocketTTS no longer splits or rewrites contextual hyphen usage in words, subtraction expressions, ISO-style dates, phone-number-like values, or numeric ranges.

---

## [1.0.1] - 2026-05-01

### Fixed

- Normalized numbered list markers written as `1)` into `1.` before PocketTTS synthesis while preserving parenthetical aside handling.

---

## [1.0.0] - 2026-04-05

Baseline tracked release of the KeyVox PocketTTS runtime package.

This entry establishes the first explicit package version for `KeyVoxTTS` and marks the current PocketTTS runtime behavior as the starting point for future package-level release tracking inside the monorepo.

### Includes

- A package-owned Swift wrapper around the local PocketTTS runtime used for on-device speech generation.
- Shared runtime behavior for asset loading, compute-mode preparation, and streamed audio frame generation.
- Package-owned text normalization and chunk planning for short-form and long-form synthesis preparation.
- Internal inference support for PocketTTS Mimi, Flow, and KV-cache model execution, along with sentence-piece tokenization utilities.
- Package regression coverage for text normalization and chunk planning behavior.

### Notes

- `1.0.0` is the baseline release-tracking point for `KeyVoxTTS`; this changelog does not attempt to reconstruct earlier internal runtime history before explicit package versioning was introduced.
- Future entries should capture meaningful runtime, normalization, chunk-planning, asset-handling, and inference-behavior changes that affect the shipped PocketTTS layer.
