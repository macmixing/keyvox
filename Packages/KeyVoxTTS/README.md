# KeyVoxTTS

`KeyVoxTTS` is KeyVox's local Swift package for PocketTTS runtime loading, text preparation, chunk planning, and streamed audio frame generation.

It provides a package-owned API boundary for local TTS inference, asset layout, compute-mode coordination, and sentence-piece tokenization without pushing PocketTTS runtime details into host targets.

## Why This Package Exists

- Keeps PocketTTS-specific runtime behavior separate from app shell concerns and separate from higher-level playback orchestration.
- Provides a stable Swift surface for local TTS through `KeyVoxPocketTTSRuntime`, `KeyVoxTTSVoice`, and `KeyVoxTTSAudioFrame`.
- Isolates Core ML inference, asset loading, text normalization, and chunk planning inside one package boundary.
- Keeps host integration simple: consumers can `import KeyVoxTTS` instead of wiring model layout and inference internals directly.

## Design Goals

- Local-first: built for on-device speech generation with local PocketTTS assets.
- Thin public surface: expose a small stable Swift API while keeping runtime internals package-owned.
- Clear asset expectations: model layout, asset loading, and validation stay close to the runtime that depends on them.
- Deterministic preparation: text normalization and chunk planning remain package-owned so host behavior stays consistent.
- Testability: text preparation and chunk planning behavior can be validated through package tests without app-target coupling.

## What Lives Here

`KeyVoxTTS` is responsible for reusable PocketTTS runtime behavior, including:

- public runtime loading and streaming entry points through `KeyVoxPocketTTSRuntime`
- local asset layout and model loading through `KeyVoxTTSAssetLayout` and `PocketTTSAssetLoader`
- the model source through `PocketTTSModelSource`: the repository and revision the engine comes from, the engine files and the voice encoder files with their SHA-256 values and sizes, and their download URLs, shared by every host that installs the engine and by `Tools/KeyVoxVoiceCreation`
- the source of the voices KeyVox makes itself through `KeyVoxVoiceSource`: the repository and revision they come from and their download URLs
- streamed audio frame models through `KeyVoxTTSAudioFrame`, each carrying its chunk's compute report through `KeyVoxTTSChunkCompute`
- voice and error modeling through `KeyVoxTTSVoice` and `KeyVoxTTSError`
- text normalization and chunk planning through `PocketTTSTextNormalizer` and `PocketTTSChunkPlanner`
- Core ML inference utilities for Mimi, Flow, and KV-cache model execution
- sentence-piece parsing and tokenization support
- package-owned compute-mode coordination for foreground and background-safe runtime preparation

## What Does Not Live Here

This package intentionally does not own:

- app playback orchestration
- replay caching or transport UI
- voice catalogs, install layout and state, install flows, or model repair UI
- unlock logic, monetization, or settings presentation
- app lifecycle routing or scene coordination
- transcript UI or transport copy

Those concerns belong in host application targets. `KeyVoxTTS` stays focused on the PocketTTS runtime layer itself.

## Package Layout

- `Package.swift`
  Declares the `KeyVoxTTS` library product and supported platforms.
- `Sources/KeyVoxTTS/KeyVoxPocketTTSRuntime/KeyVoxPocketTTSRuntime.swift`
  Public runtime wrapper for loading assets and generating streamed audio.
- `Sources/KeyVoxTTS/KeyVoxPocketTTSRuntime/KeyVoxPocketTTSRuntime+Assets.swift`
  Runtime asset preparation helpers and model loading support.
- `Sources/KeyVoxTTS/KeyVoxPocketTTSRuntime/KeyVoxPocketTTSRuntime+WarmUp.swift`
  Warm-up that runs the loaded models and a voice once before the first request.
- `Sources/KeyVoxTTS/KeyVoxPocketTTSRuntime/KeyVoxPocketTTSComputeModeController.swift`
  Package-owned compute-mode coordination for runtime preparation.
- `Sources/KeyVoxTTS/KeyVoxPocketTTSRuntime/KeyVoxPocketTTSStreamGenerator.swift`
  Stream generation support for producing `KeyVoxTTSAudioFrame` output.
- `Sources/KeyVoxTTS/KeyVoxTTSAssetLayout.swift`
  Canonical PocketTTS asset path and layout helpers.
- `Sources/KeyVoxTTS/KeyVoxTTSAudioFrame.swift`
  Public audio frame model used by host playback layers.
- `Sources/KeyVoxTTS/KeyVoxTTSChunkCompute.swift`
  Public report of what a frame's chunk has cost to compute so far.
- `Sources/KeyVoxTTS/KeyVoxTTSError.swift`
  Package-owned runtime and asset-loading errors; their messages are translatable.
- `Sources/KeyVoxTTS/Resources/Localizable.xcstrings`
  Translations of the error messages, read with `NSLocalizedString` from the package bundle.
- `Sources/KeyVoxTTS/PocketTTSModelSource.swift`
  Public model source: repository, revision, engine and voice encoder files, and download URLs.
- `Sources/KeyVoxTTS/KeyVoxVoiceSource.swift`
  Public source of the voices KeyVox makes itself: repository, revision, voice prompt directory, and download URLs.
- `Sources/KeyVoxTTS/HuggingFaceFileURL.swift`
  Internal download URL builder shared by both sources.
- `Sources/KeyVoxTTS/PocketTTSModelFile.swift`
  Public model file entry: repository path, SHA-256 value, and size.
- `Sources/KeyVoxTTS/KeyVoxTTSVoice.swift`
  Voice metadata surface for installed PocketTTS voices.
- `Sources/KeyVoxTTS/KeyVoxTTSVoice+PlaybackGain.swift`
  Each voice's playback gain, which the runtime applies to its speech so every voice plays at the same loudness.
- `Sources/KeyVoxTTS/PocketTTSAssetLoader.swift`
  Internal asset-loading helpers.
- `Sources/KeyVoxTTS/PocketTTSChunkPlanner.swift`
  Package-owned text chunk planning for long-form synthesis.
- `Sources/KeyVoxTTS/PocketTTSTextNormalizer.swift`
  Package-owned text normalization before synthesis.
- `Sources/KeyVoxTTS/PocketTTSTransformer.swift`
  The speech transformer: voice and text prefill, and the generation steps.
- `Sources/KeyVoxTTS/PocketTTSWeightFile.swift`
  Read-only mapping of a compiled model's weights.
- `Sources/KeyVoxTTS/PocketTTS*.swift`
  Internal inference helpers, constants, and model execution support.
- `Sources/KeyVoxTTS/SentencePiece*.swift`
  Sentence-piece parsing and tokenization support used by the runtime.
- `Tests/KeyVoxTTSTests/PocketTTSWeightFileTests.swift`
  Regression coverage for reading weights in place and refusing damaged files.
- `Tests/KeyVoxTTSTests/PocketTTSChunkPlannerTests.swift`
  Package-owned regression coverage for text normalization and chunk planning behavior.

## Main Entry Points

### `KeyVoxPocketTTSRuntime`

`KeyVoxPocketTTSRuntime` is the package's public runtime-facing wrapper.

It is responsible for:

- loading a PocketTTS asset directory
- preparing model assets for inference
- coordinating compute mode
- generating streamed audio frames
- keeping runtime-level TTS behavior package-owned

It is created with `init(assetLayout:linguisticAnalyzer:)`, which loads nothing:

- `prepareIfNeeded()` loads the models, the constants, and the decoder's initial state at the same time; concurrent callers share one load instead of loading the models twice
- the models run on the CPU in every compute mode, because Core ML's GPU engine writes a copy of a model's weights to storage on every load; the speech transformer, which holds most of the weights, runs in `PocketTTSTransformer` and reads them in place from the installed `flowlm_step` model
- the compute mode only marks the frames, so a host can follow which mode it asked for
- `prepareVoiceIfNeeded(_:)` also loads a voice
- `warmUp(voice:)` loads the models and the voice and makes a few throwaway frames, so the first request runs on models that have already run
- `synthesizeStreaming(text:voice:fastModeEnabled:seed:startingChunkIndex:)` streams the text's speech; `startingChunkIndex` skips the chunks before it, so a host can pick up a request where an earlier stream of the same text stopped, and frames keep their indices in the whole text

### `KeyVoxTTSAssetLayout`

`KeyVoxTTSAssetLayout` defines the expected asset shape for PocketTTS model directories and keeps path resolution consistent across host targets.

### `PocketTTSTextNormalizer`

`PocketTTSTextNormalizer` performs package-owned text cleanup before synthesis, including normalization needed for chunk planning and sentence preparation.

### `PocketTTSChunkPlanner`

`PocketTTSChunkPlanner` breaks prepared text into synthesis-friendly chunks for short-form and long-form generation while preserving more natural boundaries where possible.

### `KeyVoxTTSAudioFrame`

`KeyVoxTTSAudioFrame` is the package-owned public model used to hand synthesized audio frames to host playback layers.

### `KeyVoxTTSChunkCompute`

Every frame the stream generator delivers carries a `KeyVoxTTSChunkCompute`: the text prefill steps its chunk ran and the time they took, the compute time and samples the chunk has generated through that batch, the most prefill steps any later chunk runs, the most generation steps that can run between two deliveries of audio, and the most samples the request can still generate after that batch, each unfinished chunk counted at its generation limit. Host playback layers use it to size their buffer from the request's own compute.

## Asset Expectations

The runtime expects a valid PocketTTS asset directory with the model artifacts required by the current package layout. Asset loading, path resolution, and runtime preparation are package-owned so host applications do not need to understand internal PocketTTS file structure.

## Using The Package

Example:

```swift
import Foundation
import KeyVoxTTS

func makeRuntime(assetDirectoryURL: URL) -> KeyVoxPocketTTSRuntime {
    KeyVoxPocketTTSRuntime(assetLayout: KeyVoxTTSAssetLayout(rootDirectoryURL: assetDirectoryURL))
}
```

The package intentionally stops at the runtime boundary. Host code decides where text comes from, how assets are installed, and how generated audio frames are played.

## Testing

The package includes focused coverage under `Tests/KeyVoxTTSTests/`, including:

- text normalization behavior
- chunk planning behavior
- long-form chunk sizing behavior
- punctuation-preserving boundary behavior
- reading model weights in place

Run the package tests with:

```bash
swift test --package-path Packages/KeyVoxTTS
```

## Platform Support

The package currently declares:

- macOS 13+
- iOS 18+

## Maintenance Notes

- Keep PocketTTS runtime behavior package-owned and keep host playback orchestration elsewhere.
- Preserve the small public API surface when changing inference internals.
- Prefer package-level fixes for normalization, chunking, and runtime behavior instead of leaking them into app targets.
- Add package regressions whenever text preparation, chunk planning, asset loading, or runtime behavior changes.
