# KeyVoxCore

`KeyVoxCore` is the shared engine package behind KeyVox's local-first dictation pipeline.

It holds the reusable transcription, dictionary, normalization, list-formatting, and audio-processing logic that can be wired into platform-specific hosts without moving product behavior into UI or app-lifecycle code.

## Why This Package Exists

- Keeps the speech engine separate from app shell concerns such as windows, settings presentation, overlay rendering, and platform lifecycle.
- Makes the core pipeline testable in isolation with deterministic unit coverage.
- Uses package-owned resources so shared behavior does not depend on app-target-only file layout.
- Provides a stable package boundary for the engine code that KeyVox relies on across host environments.

## What Lives Here

`KeyVoxCore` is responsible for reusable engine behavior, including:

- Whisper-backed transcription orchestration through `WhisperService`.
- Dictation pipeline composition through `DictationPipeline`.
- Post-processing through `TranscriptionPostProcessor`.
- Custom dictionary persistence, indexing, correction, and hint-prompt generation.
- Deterministic list detection and rendering.
- Audio chunking, silence policy helpers, signal metrics, and capture post-processing.
- Replacement scoring using the lexicon and phonetic encoder from `KeyVoxPronunciation`.

## What Does Not Live Here

This package intentionally does not own host-application concerns:

- Window or scene lifecycle
- Settings UI
- Overlay visuals or branding
- Keyboard hooks or global event monitoring
- Paste injection strategy
- Update feeds or release checks
- Cloud sync coordinators or platform persistence policy outside the package's own local stores

That split is intentional. `KeyVoxCore` should stay focused on reusable engine behavior, while host targets remain responsible for integration seams and user-facing application structure.

## Design Goals

- Local-first: the engine is built for on-device transcription and deterministic text cleanup.
- Strict separation of concerns: package logic stays reusable and UI-agnostic.
- Predictable behavior: normalization and formatting are staged deliberately, not opportunistically.
- Fail-safe persistence: dictionary storage favors durability and explicit degraded-state reporting over silent loss.
- Testability: pure helpers and clear orchestration boundaries are preferred so behavior can be covered by package tests.

## Package Layout

- `Package.swift`
  Declares the `KeyVoxCore` library product and the local dependency on `KeyVoxWhisper`.
- `Sources/KeyVoxCore/Transcription/`
  High-level pipeline assembly and post-processing entry points.
- `Sources/KeyVoxCore/Transcription/TextTagging/`
  The text tagger contract, no-op implementation, shared word offsets, and edit application.
- `Sources/KeyVoxCore/Transcription/SeamRedecode/`
  The live seam re-decode session, its decode windows, and the verdict for each chunk join.
- `Sources/KeyVoxCore/Services/Whisper/`
  Whisper model lifecycle, chunk transcription flow, retry heuristics, and paragraph-aware chunk assembly.
- `Sources/KeyVoxCore/Language/`
  Dictionary models, matching, phonetic scoring, and pronunciation-lexicon access.
- `Sources/KeyVoxCore/Lists/`
  Spoken-list detection, run selection, item cleanup, and rendering.
- `Sources/KeyVoxCore/Normalization/`
  Small focused text-normalization passes used by the post-processing pipeline.
- `Sources/KeyVoxCore/Audio/`
  Shared signal metrics, silence policy, capture classification, and frame post-processing helpers.
- `Sources/KeyVoxCore/Resources/Localizable.xcstrings`
  Translations of the dictionary messages, the `Auto Detect` language option, and the fallback microphone name, read through `KeyVoxCoreResources.bundle`.
- `Tests/KeyVoxCoreTests/`
  Package-owned regression coverage for engine behavior.

## Core Runtime Flow

At a high level, the package is designed to support this engine flow:

1. Audio frames are segmented conservatively with `AudioParagraphChunker` when paragraph-aware transcription is enabled. While the user is still talking, a host can feed the recording to a `DictationSeamRedecodeSession`, which re-decodes the audio around each long pause on the engine's loaded model.
2. `WhisperService` runs inference through `KeyVoxWhisper`, tracks request lifecycle, and reports likely no-speech outcomes.
3. `DictationPipeline` coordinates transcription, post-processing, word-count recording, and final text handoff to a host-provided paste boundary. Given a seam re-decode session, it first waits for that session's decode in flight; cancelling the session during that wait ends the run without a result, as a provider cancel does.
4. `TranscriptionPostProcessor` tags the text once when the host injects a tagger, then applies ordered cleanup stages, including dictionary correction, list formatting, and targeted normalization passes.
5. The host app remains responsible for where audio came from and what happens with the final text.

## Main Entry Points

### `WhisperService`

`WhisperService` is the package's inference-facing runtime service.

It is responsible for:

- Resolving the model path through an injected closure
- Warming and unloading the model
- Running transcription on frame buffers or audio files
- Managing dictionary hint prompts
- Tracking active requests so stale completions do not overwrite current state
- Reporting likely no-speech results for higher-level orchestration

This type is `@MainActor` because it exposes observable runtime state and is intended to be owned by a host coordinator.

### `DictationPipeline`

`DictationPipeline` is the package's clean orchestration boundary for:

- running transcription
- applying post-processing
- recording spoken-word totals through a host-provided callback
- handing final text back to the host through a paste callback

The pipeline does not know about windows, controls, or clipboard behavior. Those remain external integration details.

### `DictationTextTagging`

Taggers receive the original text, locale context, and protected UTF-16 ranges, plus the
transcription engine and the indices of words whose sentence break sits where the engine's
chunks were joined. `TranscriptionProviderResult.engine` names the engine, and
`DictationChunkJoins` finds the joins in the paragraphs rendering, where a blank line marks them.
When a tagger joins two sentences, `DictationJoinedWordCasing` lowercases the next word if it is an
ordinary dictionary word whose only capital marked the removed sentence start; names keep theirs.
`ContinuationCapital` owns that check for this step and for Whisper's chunk assembly.
`DictationChunkAssembly` joins chunk texts for both engines and records the silence boundary frame of
each chunk join as `TranscriptionProviderResult.chunkJoinFrames`. When the dictation's pauses were
re-decoded, `DictationTextTaggerInput.chunkJoinRedecodes` holds an entry for every chunk join: true
when the re-decode joined the sentences, false otherwise. Without re-decodes it is empty.
`DictationWordSpan` gives the tagger and applier the same zero-based word indices.
Both callers supply the same lexicon lookup for leading and trailing apostrophes.
Boundary edits target the gap before a word. Casing edits target one word.

`DictationTextTagEditApplier` maps edits before applying them right to left. For paired
inline and paragraph text, a lock or invalid target in either version vetoes the edit
in both. Only a boundary repair can collapse a paragraph break.

Hosts inject a tagger factory into `TranscriptionPostProcessor`, which builds it once on
a background queue so neither the host's main thread nor dictionary updates wait for it;
the first tagging does. Without one the post-processor uses `NoOpDictationTextTagger`.
`TranscriptionProtectedSpanResolver` collects the locks from read-only range queries on the
normalizers that own them: dictionary matches (including exact entries and dictionary emails),
email addresses, websites, spoken punctuation and colon commands, and ellipsis forms. Its own
token check adds tokens with digits, code symbols, a period, question mark or exclamation
mark followed by a letter or digit, file extensions, or stylized casing.
`DictationPipeline` tags the inline text once per utterance through `tagTextsAsync`, applies
the edits to both renderings, then processes the output and every deterministic variant with
`skipTextTagging`. The host's `localeContextProvider` supplies the configured language and
region; the ASR language replaces the host value for each utterance. When the engine reports no
language, as Parakeet does, and the configured language is automatic, the pipeline tags in the
language `NLLanguageRecognizer` identifies in the transcript; platforms without NaturalLanguage
leave it unset. `textTagProposalAsync`
returns the inputs and edits of that same step without applying them, for offline replay.

### Seam re-decode

`DictationSeamRedecodeSession` takes the recording's 16 kHz frames as they arrive, from any thread.
Every 0.5 s of new audio it asks `AudioParagraphChunker` for its silent runs. A pause is decoded once
1 s of audio follows it and again once 3 s follow; the later text replaces the earlier one. Decodes
run one at a time through `DictationSeamRedecoding` on the model the engine already holds, and are
skipped while it transcribes. `DictationSeamWindow` defines what each decode hears: Whisper decodes
detected speech up to 3 s on each side of the pause with gaps shortened, and Parakeet decodes the
contiguous audio from 3 s before the pause to 3 s after it. `finish()` waits only for the decode in
flight and drops the ones still queued; `cancel()` also marks the dictation waiting on the session as
abandoned. `DictationSeamRedecodes` finds the text for each blank line of the paragraphs rendering by
the pause that holds its boundary frame, and returns none when no decode finished or another engine
transcribed the dictation. `DictationSeamRedecodeVerdict` gives each chunk join the text of the last
blank line before its word and aligns the words around the join with that text; a join is confirmed
only when the text holds those words without a sentence mark between them.
`SwitchableDictationProvider` forwards re-decodes to the active engine.

### `TranscriptionPostProcessor`

`TranscriptionPostProcessor` turns raw model output into final text suitable for insertion.

Its staged pipeline currently covers:

- text tagging, when a tagger is injected and the caller has not already tagged the text
- email literal cleanup
- dictionary matching and correction
- idiom normalization
- colon and math normalization
- optional list formatting
- laughter cleanup
- character-spam cleanup
- time normalization
- website/domain normalization
- four-digit quantity grouping
- whitespace cleanup
- sentence capitalization
- terminal punctuation finishing
- optional all-caps override

The ordering is deliberate. Earlier stages stabilize structure, while later stages clean up residual model output without fighting the structural passes that came before them.

### `DictionaryStore`

`DictionaryStore` is the package-owned persistence layer for custom vocabulary.

It provides:

- local add, update, delete, and replace-all operations
- duplicate protection based on normalized phrase comparison
- disk-backed persistence with backup recovery
- degraded durability reporting when backup writes fail
- persisted snapshot freshness metadata
- prompt generation through `whisperHintPrompt(...)` for vocabulary-aware inference

This store is intentionally conservative. Invalid sync snapshots are rejected, corrupted files are quarantined, and recovery paths are surfaced through observable warnings instead of being hidden.

### `DictionaryMatcher`

`DictionaryMatcher` owns correction logic for custom phrases and dictionary-backed email recovery.

Internally it uses:

- normalized tokenization
- phonetic and textual scoring
- overlap resolution
- split-join evaluation
- stylized-match guards
- common-word protection

The goal is to preserve valid dictionary corrections without letting ordinary prose collapse into false positives.

### List Formatting Types

The list subsystem is built from focused reusable pieces:

- `ListPatternDetector`
- `ListPatternRunSelector`
- `ListRenderer`
- `ListFormattingEngine`

Public supporting models such as `DetectedList`, `DetectedListItem`, and `ListRenderMode` make the behavior usable outside the package's internal pipeline when needed.

### Audio Helpers

The audio utilities in this package are intentionally narrow and reusable:

- `AudioParagraphChunker` finds conservative chunk boundaries from silence windows.
- `AudioSignalMetrics` provides pure signal metrics such as RMS and peak values.
- `AudioSilenceGatePolicy` defines shared silence thresholds.
- `AudioCaptureClassifier` applies shared capture-quality heuristics.
- `AudioPostProcessing` keeps reusable frame-cleanup behavior out of host-specific recorder code.
- `TranscriptionSignalConditioner` lifts quiet speech during transcription normalization with a soft limit, leaving normal-level captures, isolated clicks, and steady background noise alone.

## Pronunciation Resources

Core uses the [KeyVoxPronunciation product](../KeyVoxLinguistics/README.md#english-pronunciation)
for English dictionary matching and Whisper continuation casing. The lexicon,
common-word list, source records and licenses ship in that product’s bundle.

## Dependency

`KeyVoxCore` depends on the local `KeyVoxWhisper` package for the Swift wrapper around `whisper.cpp`.

That dependency boundary is deliberate:

- `KeyVoxWhisper` handles the native transcription bridge.
- `KeyVoxCore` handles engine behavior built around that bridge.

## Using The Package

The exact host wiring will vary, but the intended layering looks like this:

1. The host provides a model-path resolver and owns a `WhisperService`.
2. The host owns a `DictionaryStore` rooted at its chosen base directory.
3. The host creates a `TranscriptionPostProcessor`.
4. The host builds a `DictationPipeline` by injecting:
   - a transcription provider
   - dictionary entry access
   - formatting and capitalization settings
   - word-count recording behavior
   - final text insertion behavior
5. The host passes captured audio frames into the pipeline and reacts to the result.

Example:

```swift
import Foundation
import KeyVoxCore

@MainActor
func makePipeline(baseDirectoryURL: URL, modelURL: URL) -> DictationPipeline {
    let dictionaryStore = DictionaryStore(baseDirectoryURL: baseDirectoryURL)
    let postProcessor = TranscriptionPostProcessor()
    let whisperService = WhisperService(modelPathResolver: { modelURL.path })

    return DictationPipeline(
        transcriptionProvider: whisperService,
        postProcessor: postProcessor,
        dictionaryEntriesProvider: { dictionaryStore.entries },
        autoParagraphsEnabledProvider: { true },
        listFormattingEnabledProvider: { true },
        capsLockEnabledProvider: { false },
        listRenderModeProvider: { .multiline },
        recordSpokenWords: { _ in },
        pasteText: { finalText in
            print(finalText)
        }
    )
}
```

The package intentionally stops at the engine boundary. The host decides how audio is captured, how settings are stored, and how final text is delivered.

## Testing

The package ships with focused unit coverage under `Tests/KeyVoxCoreTests/`, including:

- transcription pipeline behavior
- dictionary matching and persistence
- normalization regressions
- list detection and rendering
- dictionary matching with bundled pronunciations and replacement scoring
- Whisper chunking and request-state safety
- audio post-processing and silence heuristics

Run the package tests with:

```bash
swift test --package-path Packages/KeyVoxCore
```

## Platform Support

The package currently declares:

- macOS 13.3+
- iOS 18.0+

That platform declaration reflects the package manifest today. The package itself is structured as shared engine code and is intentionally kept separate from host-application UI concerns.

## Maintenance Notes

- Keep reusable behavior in this package and host-specific integration outside it.
- Prefer small focused helper types over large cross-cutting utility files.
- Preserve deterministic pipeline ordering when adjusting post-processing.
- Treat pronunciation resources and dictionary behavior as package-owned engine data, not app-owned presentation details.
- Add regressions for edge cases whenever matcher, normalization, or chunking behavior changes.
