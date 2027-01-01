# KeyVoxParakeet

`KeyVoxParakeet` is KeyVox's local Swift wrapper around the Parakeet transcription runtime used for on-device Core ML inference.

It provides a package-owned API boundary for Parakeet model loading, runtime lifecycle, transcription, cancellation, and vocabulary-aware decoding without pushing Core ML runtime details into host targets.

## Why This Package Exists

- Keeps Parakeet-specific transcription behavior separate from app shell concerns and separate from `KeyVoxCore` pipeline orchestration.
- Provides a stable Swift surface for Parakeet-backed transcription through `Parakeet`, `ParakeetParams`, and `ParakeetSegment`.
- Isolates Core ML backend details, decoder logic, and vocabulary loading inside one package boundary.
- Keeps host integration simple: consumers can `import KeyVoxParakeet` instead of wiring backend internals directly.

## Design Goals

- Local-first: built for on-device transcription with local model assets.
- Thin public surface: expose a small stable Swift API while keeping backend details internal.
- Clear runtime ownership: model loading, request invalidation, cancellation, and unloading stay package-owned.
- Backend isolation: Core ML implementation details remain separate from package consumers.
- Testability: runtime behavior can be validated through package tests without app-target coupling.

## What Lives Here

`KeyVoxParakeet` is responsible for reusable Parakeet runtime behavior, including:

- public transcription entry points through `Parakeet`
- inference configuration through `ParakeetParams`
- runtime lifecycle and request invalidation through `ParakeetRuntime`
- Core ML backend loading and decoding under `ParakeetCoreML/`
- vocabulary loading through `ParakeetVocabulary`
- package-owned Parakeet error types and segment models

## What Does Not Live Here

This package intentionally does not own:

- dictation pipeline orchestration
- list formatting or text normalization
- dictionary correction or persistence
- audio capture, chunking, or silence policy
- UI, settings, overlays, or app lifecycle
- paste behavior or host integration policy

Those concerns belong in other package or app boundaries. `KeyVoxParakeet` stays focused on the Parakeet runtime layer itself.

## Package Layout

- `Package.swift`
  Declares the `KeyVoxParakeet` library product and supported platforms.
- `Sources/KeyVoxParakeet/Parakeet.swift`
  Public wrapper for loading a model, running transcription, cancelling, and unloading.
- `Sources/KeyVoxParakeet/ParakeetParams.swift`
  Public inference options such as language, timestamps, and alternatives.
- `Sources/KeyVoxParakeet/ParakeetRuntime.swift`
  Internal runtime ownership, backend selection, request invalidation, and unload behavior.
- `Sources/KeyVoxParakeet/ParakeetVocabulary.swift`
  Vocabulary loading and token classification.
- `Sources/KeyVoxParakeet/ParakeetError.swift`
  Package-owned runtime and initialization errors with translatable descriptions.
- `Sources/KeyVoxParakeet/KeyVoxParakeetLocalization.swift`
  Bundle used for translations: the package bundle on Apple platforms and the English text written in code elsewhere, so portable hosts never need the resource bundle at runtime.
- `Sources/KeyVoxParakeet/Resources/Localizable.xcstrings`
  Translations of the error descriptions.
- `Sources/KeyVoxParakeet/Segment.swift`
  Public transcription result models.
- `Sources/KeyVoxParakeet/Wordings/`
  Other wordings for a part of a transcription, and the search for how likely the model is to write them.
- `Sources/KeyVoxParakeet/ParakeetCoreML/`
  Internal Core ML backend implementation, support helpers, tensor bridging, inference, and decoding.
- `Tests/KeyVoxParakeetTests/ParakeetTests.swift`
  Package-owned regression coverage for runtime and vocabulary behavior.

## Main Entry Points

### `Parakeet`

`Parakeet` is the package's public runtime-facing wrapper.

It is responsible for:

- loading a model from a URL
- storing current `ParakeetParams`
- running transcription on audio frames
- exposing metadata-aware transcription results
- comparing other wordings with the recording of the last transcription, where the runtime can. What the model answered while it transcribed settles most of them, and a limit holds for how often it runs again for the others.
- cancelling an active transcription
- unloading the runtime

### `ParakeetParams`

`ParakeetParams` holds public inference configuration for:

- `languageCode`
- `enableTimestamps`
- `maxAlternatives`
- `keepsRecording`, for results that other wordings can be compared with

The package keeps these options package-owned so host code does not need to understand backend-specific request plumbing.

### `ParakeetRuntime`

`ParakeetRuntime` is the internal lifecycle owner for:

- backend construction
- request identity tracking
- stale request invalidation
- cancellation behavior
- runtime unload behavior
- deciding whether a model URL can produce a default backend

This keeps stateful runtime logic out of the public wrapper and out of host application code.

### `ParakeetCoreMLBackend`

The Core ML backend under `Sources/KeyVoxParakeet/ParakeetCoreML/` is responsible for:

- loading Parakeet model artifacts from a model directory
- handling tensor and `MLMultiArray` bridging
- running encoder and decoder inference
- applying decoding logic to produce transcription output

The package hides that implementation behind `ParakeetRuntimeBackend`. Platform
adapters can implement this public speech-inference contract and supply a
`backendFactory` to `Parakeet` without exposing their model runtime to callers.

### `ParakeetVocabulary`

`ParakeetVocabulary` loads the packaged vocabulary JSON from the model directory and supports:

- token lookup by ID
- token classification

This keeps vocabulary logic out of the app layer and close to the Parakeet runtime that depends on it.

## Model Expectations

The default backend expects a model URL that resolves to a local directory. If the URL does not point to a local file URL, initialization fails. If the file system entry does not exist, initialization fails. If the entry is a file instead of a directory, the runtime currently treats that as unavailable for the default backend.

Vocabulary loading expects a Parakeet vocabulary JSON inside the model directory and supports the current canonical and fallback file names used by this package.

## Using The Package

Example:

```swift
import Foundation
import KeyVoxParakeet

func transcribe(audioFrames: [Float], modelURL: URL) async throws -> [ParakeetSegment] {
    let runtime = try Parakeet(
        fromModelURL: modelURL,
        withParams: ParakeetParams(
            languageCode: "en",
            enableTimestamps: false,
            maxAlternatives: 1
        )
    )

    defer {
        runtime.unload()
    }

    return try await runtime.transcribe(audioFrames: audioFrames)
}
```

The package intentionally stops at the runtime boundary. Host code decides where audio came from, how model directories are resolved, and what happens with the resulting transcription.

## Testing

The package includes focused runtime coverage under `Tests/KeyVoxParakeetTests/`, including:

- initialization failure handling
- runtime unavailable behavior
- cancellation behavior
- metadata mapping
- decoder projection helpers

Run the package tests with:

```bash
swift test --package-path Packages/KeyVoxParakeet
```

## Platform Support

The shared API compiles for Android with Swift 6.3.3. The default Core ML backend
remains Apple-only. On other platforms, selecting a model directory without an
injected backend throws `ParakeetError.runtimeUnavailable`; Parakeet inference
there is **UNRESOLVED**, not functional or a placeholder transcription.

The runtime boundary also applies to future Linux and Windows adapters. It owns
transcription, cancellation, and unloading, with no UI dependency. A real
non-Apple model runtime and compatible model assets still need to be connected.

The package currently declares:

- macOS 13+
- iOS 18+

## Maintenance Notes

- Keep Parakeet runtime behavior package-owned and keep higher-level dictation orchestration elsewhere.
- Preserve the small public API surface when changing backend internals.
- Prefer backend-specific fixes inside this package instead of leaking them into host code.
- Add package regressions whenever runtime lifecycle, decoding, or vocabulary behavior changes.
