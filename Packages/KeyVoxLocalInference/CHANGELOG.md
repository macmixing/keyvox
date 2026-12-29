# Changelog

All notable changes to `KeyVoxLocalInference` will be documented in this file.

The format loosely follows Keep a Changelog and the package uses semantic versioning for internal local inference tracking within the KeyVox monorepo.

---

## [1.0.6] - 2026-12-25

Faster rewrites with unchanged text on iPhone, iPad, and Apple silicon Macs that run the model on the GPU, and a smaller memory footprint while a rewrite model is loaded. iOS runtime startup without unused Metal work. Runtime start ahead of the first model load on macOS.

### Includes

- Rebuilt the iPhone and iPad binary in `llama.xcframework` from the llama.cpp `b9093` release source with new CPU kernels for quantized weights and prompt reading.
- Added `ggml_backend_cpu_set_exact_small_batches` to that binary. It is off by default. While on, batches of up to 31 tokens score exactly as the same tokens decoded one at a time.
- On iPhone and iPad, rewrites now guess the next tokens from the source text and check up to 15 guesses in one pass, which writes the same reply in less time.
- Functions that only the rebuilt binary has are looked up in that binary, also when an app links another library with the same ggml names.
- Added `Artifacts/build-llama-ios.sh` and `Artifacts/llama-patches`, which rebuild the binary from the pinned source commit.
- Added rounding tests that compare the engine's matrix products with the released iPhone binary and small batches with single tokens, and `Artifacts/check-llama-ios-rounding.sh` to run them on a Mac.
- Sized the llama context for each request instead of the full context limit. Loading creates a small context, and a request whose prompt plus maximum output needs more recreates only the context, up to the same limit.
- Kept the loaded model and re-attached its adapter when the context grows.
- Fell back to the CPU when a larger context cannot be created on the GPU, and released the model when it cannot be created at all so the next request loads it again.
- Waited for unfinished GPU work before freeing a context, so a request that ended early cannot affect the next one.
- Added whole-reply drafting. The reply is guessed from the user prompt and checked in a few wide passes, and close choices are made again with exactly the numbers one token at a time gives.
- Added a check that compares both ways of reading on the Mac's own GPU, once per launch while a model is prepared. Replies are written token by token until it has passed.
- Rebuilt the Apple silicon Mac code in `llama.xcframework` from the llama.cpp `b9093` release source with a switch for the single-token GPU kernels. It is off by default.
- Added `Artifacts/build-llama-mac.sh` and `Artifacts/llama-patches/mac`, which rebuild the binary from the pinned source commit.
- Started the iOS runtime without a Metal device, so it no longer compiles and keeps Metal kernels that CPU-only inference never runs.
- Added a way for the Mac app to start the runtime in the background without loading a model, so the one-time Metal kernel compile no longer delays the first rewrite after an install.

### Notes

- The iPhone and iPad binary is smaller, because private symbol names moved to its dSYM.
- iPhone and iPad processors without dotprod, the simulator, Intel Macs, and Macs that run the model on the processor still write one token at a time.
- The simulator binary, the Swift API, and the public headers are unchanged.
- `contextTokenLimit` keeps its meaning for chunking and for `promptTooLong`.
- The Mac binary is smaller, because private symbol names of the Apple silicon code moved to its dSYM.
- `1.0.6` bumps the tracked local inference package version for these changes.

---

## [1.0.5] - 2026-11-06

Live validation coverage for the Polished alpha-028 adapter refresh.

### Includes

- Added Polished gauntlet coverage for casual spoken reductions written out in standard form, including sentence-start and subject-free phrasing, `gotta` meaning `got a`, negation, and `ain't`.
- Added Polished gauntlet guards that keep already-standard phrasing unchanged.

### Notes

- `1.0.5` bumps the tracked local inference package version for live validation coverage around the promoted Polished alpha-028 Vibes adapter.

---

## [1.0.4] - 2026-06-06

Live validation coverage for the Polished alpha-027 adapter refresh.

### Includes

- Aligned Polished live prompt expectations with AP-style small-number behavior for ordinary non-money, non-date, non-time, non-percentage, non-year, and non-reference contexts.
- Preserved non-time wording for phrases such as `at nine` while keeping explicit time-shaped inputs formatted as times.
- Added opt-in live prompt progress logging so local adapter validation can show each running input and output.

### Notes

- `1.0.4` bumps the tracked local inference package version for live validation coverage around the promoted Polished alpha-027 Vibes adapter.

---

## [1.0.3] - 2026-05-22

Live validation coverage for refreshed Vibes adapter boundaries and factual-number repair behavior.

### Includes

- Added Casual live local-model coverage for address-shaped inputs that should stay addresses instead of becoming time expressions.
- Added coverage for numeric, digit-by-digit, spoken, and comma-grouped address number forms around north, south, east, and west street contexts.
- Added Casual live local-model coverage for money and time boundaries so dollar amounts stay money while nearby spoken times stay time.
- Added live coverage for factual number preservation around address, ordinal street, money, math, AP-style, and deleted-number rewrite repairs.
- Removed rating-formatting adapter expectations from live coverage so rating behavior is validated through deterministic AP-style repair instead of adapter-specific star-rating rules.
- Aligned live adapter validation with the promoted Casual alpha-9 and Polished alpha-026 bundled Vibes adapter resources.

### Notes

- `1.0.3` bumps the tracked local inference package version for live validation coverage around the promoted Casual alpha-9 and Polished alpha-026 Vibes adapters and the deterministic repair behavior that runs after local inference.

---

## [1.0.2] - 2026-05-20

Live validation coverage for Polished and Casual money boundary adapter behavior.

### Includes

- Added Polished live local-model coverage for adjacent money and quantity phrases, including dollar amounts followed by day counts, price ratios, star rating counts, and math expressions with money operands.
- Added Casual live local-model coverage for adjacent money and quantity phrases, including dollar amounts followed by day counts, price ratios, star rating counts, and math expressions with money operands.
- Aligned live adapter validation with the promoted Polished alpha-025 and Casual alpha-5 bundled Vibes adapter resources.

### Notes

- `1.0.2` bumps the tracked local inference package version for the live validation coverage added around the promoted money-boundary Vibes adapters.

---

## [1.0.1] - 2026-05-17

Live validation coverage for refreshed Vibes adapters.

### Includes

- Expanded Polished live local-model validation for spoken year recognition and quantity guard coverage.
- Expanded Casual live local-model validation for spoken year recognition and quantity guard coverage.
- Aligned live adapter validation with the refreshed bundled Vibes adapter resources.

### Notes

- `1.0.1` bumps the tracked local inference package version for the live validation coverage added around the refreshed Vibes adapter resources.

---

## [1.0.0] - 2026-05-13

Baseline tracked release of the KeyVox local inference package.

This entry establishes the first explicit package version for `KeyVoxLocalInference` and marks the current local language model runtime behavior as the starting point for future package-level release tracking inside the monorepo.

### Includes

- A package-owned Swift interface for local GGUF language model inference through `LocalLanguageModelGenerating` and `LlamaLocalLanguageModel`.
- Vendored `llama.xcframework` binary artifact from the official `ggml-org/llama.cpp` Apple XCFramework release artifact documented in the package artifact provenance notes.
- Local language model configuration with explicit caller-provided context token limits, thread counts, batch thread counts, and batch token counts.
- Generation requests for raw prompts and structured system/user prompts, with configurable chat-template and special-token handling.
- Model lifecycle operations for prepare, generate, and unload, with serialized inference execution through a package-owned dispatch queue.
- Optional LoRA adapter loading through caller-provided adapter URLs and adapter scale configuration.
- Mac GPU offload modes for disabled, automatic, all-layers, and explicit layer-count operation, with CPU fallback behavior when GPU loading or context creation fails.
- Typed errors for missing model files, model load failures, missing adapter files, adapter load and attach failures, context creation failures, tokenizer failures, prompt length failures, decode failures, empty output, output truncation, and cancellation.
- Generation metrics for load duration, input and output token counts, maximum-token handling, prefill duration, decode duration, total duration, and decode tokens per second.
- Package coverage for configuration defaults with explicit context limits, GPU offload mode equality, metrics, structured chat requests, cancellation, missing-model failures, and opt-in live local model/style prompt validation.

### Notes

- `1.0.0` is the baseline release-tracking point for `KeyVoxLocalInference`; this changelog does not attempt to reconstruct earlier branch work before explicit package versioning was introduced.
- Future entries should capture meaningful local model runtime, artifact, adapter, GPU offload, request configuration, error handling, metrics, lifecycle, and live validation changes.
