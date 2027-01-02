# Engineering Notes

This document contains implementation and maintainer-focused details that are intentionally kept out of the top-level README.

**Last Updated: 2026-10-28**

## Design Philosophy

KeyVox follows a strict engineering contract:

- No silent data loss.
- No hidden telemetry.
- No background collection of user speech.
- No surprise behavior.

User data is treated as sacred.  
If the clipboard is modified, it must be restored.  
If behavior changes based on a setting, it must be explicit and predictable.  
If something could fail, it must fail safely.

Paste failures can cause user-visible data loss. When paste completion cannot be verified, KeyVox must warn the user instead of silently assuming success. Prefer generic, observable verification fixes over hard-coded bundle ID policy. Bundle-specific paste trust rules are reserved for cases where the target app architecture guarantees menu paste into an available text target and must be approved intentionally.

KeyVox is designed to be local-first, transparent, and deterministic.  
Convenience must never come at the cost of trust.

## Architecture Overview

KeyVox is organized by responsibility:

- `App/`: App lifecycle plus persisted app-owned state, runtime flags, window managers, and registries (`KeyVoxApp`, `AppSettingsStore`, `MacRuntimeFlags`, `AppServiceRegistry`, `DockIconVisibilityController`, `WeeklyWordStatsStore`).
- `App/iCloud/`: Dedicated iCloud KVS sync helpers and payloads. `KeyVoxiCloudSyncCoordinator` owns dictionary plus trigger/paragraph/list-formatting convergence, `WeeklyWordStatsCloudSync` owns weekly usage convergence separately, `KeyVoxiCloudKeys` owns every KVS key, and `KeyVoxiCloudPayloads` owns the dictionary and weekly-stats payload shapes.
- `Core/Transcription/`: Runtime state machine and macOS host-side transcription orchestration split across `TranscriptionManager.swift` plus focused extensions for bindings, recording sessions, and overlay/debug work. The reusable transcribe -> post-process -> paste boundary remains extracted into `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/` (`DictationPipeline`, `TranscriptionPostProcessor`, `DictationPromptEchoGuard`). The macOS host owns capture/audio eligibility for dictionary hinting, while `KeyVoxCore` owns dictionary availability, prompt content, post-processing, and prompt-echo suppression for the persisted entries supplied by the host. The macOS host also persists the most recent successful transcription for Home-tab display after relaunch and publishes a per-successful-dictation revision for UI flows that must observe repeated identical dictations.
- `Core/DictationTriggerController.swift`: Trigger-key orchestration that converts keyboard press/release/escape state into recording-session commands and hands consumed trigger+L/P chords to the formatting action controller without owning transcription or replacement behavior.
- `Core/Vibes/`: Mac-owned KeyVox Vibes and latest-insertion change runtime. The Mac Vibes path uses a local GGUF rewrite model plus bundled LoRA adapters, not Foundation Models. `MacLocalRewriteModelManager` owns local model installation, `MacLocalRewriteInferenceService` owns cached local inference composition, `MacLocalStyleRewriteTextTransformer` bridges shared style rewrite requests to local inference, `MacVibesCoordinator` owns readiness-gated style resolution/prewarm/transform, `MacVibesIntroController` owns one-time intro eligibility, `MacVibesAccessMatrix` owns settings-state decisions, `MacDictationChangeController` owns latest untouched dictation Vibe and deterministic paragraph/list changes, `MacFormattingShortcutMonitor` owns safe chord interception, `MacFormattingTriggerActionController` owns formatting feedback/action orchestration, `MacVibesTriggerActionController` owns quick-tap orchestration and the Vibes trigger-key interaction toggle gate, and `MacTriggerTapClassifier` keeps single/double tap timing separate from recording orchestration.
- `Core/Audio/`: Selected-device `AVAudioEngine` capture, deterministic multichannel-to-mono mixing, stream processing, silence classification, and threshold policy.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/` and `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/`: Deterministic dictionary correction and list parsing/rendering, with matcher evaluation strategies organized under `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/` (`Helpers/`, `SplitJoin/`, and strategy files). `DictionaryMatcher+SpelledUppercaseGuard.swift` owns shared phonetic validation for uppercase dictionary sequences. `DictionaryEntryIndex.swift` finds the entries each matching rule can use without scoring the whole dictionary, and `DictionaryMatcher+StandardCandidateShortlist.swift` limits standard scoring to entries that can meet `ReplacementScorer.minimumPhoneticSimilarity`; a change to that minimum's rule has to be reflected in the shortlist. `DictionaryMatcher+ExactMultiTokenJoin.swift` owns exact three- and four-token joins into a canonical entry with fewer tokens, accepting a candidate only when every entry token is spelled exactly by consecutive observed tokens that together cover the whole window. `DictionaryInitialEntries.swift` defines the single `KeyVox` entry that a host may persist for a genuine fresh installation; matching itself uses only the entries supplied by the user dictionary.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/`: Ordered pure normalization stages used by post-processing: early literal cleanup, pre-list normalization, late model-output cleanup, and final finishers. The individual passes remain small and composable, while the documented contract stays centered on stable ordering boundaries rather than every micro-pass. Shared normalization utilities (for example URL/domain/email-safe capitalization guards) also live here.
- `Packages/KeyVoxLinguistics/`: Shared linguistic provider contracts, native and portable analyzers, feature availability, UTF-16 token/range models, normalized language identifiers, analysis-health evaluation, and lazy health-based fallback routing.
- `Packages/KeyVoxModels/`: Shared model artifact identity and streaming checksum verification. App-owned catalogs and installers retain lifecycle and install-layout responsibility.
- `Packages/KeyVoxState/`: Shared observable-state vocabulary used by `WhisperService`, `ParakeetService`, `DictionaryStore`, and `PromotionCenter`. Apple builds map it directly to Combine so existing `Published` projections and `ObservableObject` behavior remain intact.
- `Packages/KeyVoxPromotions/`: Campaign manifest loading, lenient decoding, eligibility, choosing the leading campaign, persisted state, and the published browsable and current-campaign surfaces.
- `Packages/KeyVoxVoiceActivity/`: Shared Silero model, detector protocol, actor-isolated runtime, standard thresholds, and speech-segment results used by both dictation providers, plus the live detector behind the recording indicator.
- `Packages/KeyVoxTextComposition/`: Platform-neutral policy for composing finalized dictation with adjacent editor text. It owns leading capitalization, calendar-date and link-prefix protection, leading spacing, quote classification, sentence-boundary rules, adjacent terminal-punctuation decisions, and trailing-separator decisions. It returns text plus any required following-character deletion as data, but never reads Accessibility state or performs insertion.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/SkippedPassages/`: Compares every model reply with its dictated chunk before output repair. `SkippedPassageComparison` finds long stretches that are missing and not said again near by, without counting a spoken number or spelled code the reply wrote out in its place, `SkippedPassageRestorer` rewrites only those stretches once more and falls back to the dictated words when that fails or skips again, and `SkippedPassageJoiner` puts them back with the dictated punctuation, capitals, and paragraph breaks. A stretch never starts or ends inside an amount. A complete rewrite makes no second model call.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/HalfFinishedCorrectionFinisher.swift`: Compares every model reply with its dictated chunk too. When the reply corrected a number and still kept the correction in the next sentence, both dictated sentences are rewritten once more as one, and the result is used only when nothing but the correction is gone.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/WholeHourTimes.swift`: Gives the model a full hour without its minutes, which it corrects more reliably, and writes them back after output repair.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/OutputRepair/`: Deterministic post-model Vibes repair. `RepairTokenization` obtains roles and lemmas through the injected shared linguistic analyzer. `PunctuationRepair` preserves punctuation facts first, with `DeletedPhraseCommas` removing a comma next to words the model removed only when word roles show the sentence runs on without it, `TerminalPunctuationBoundaryRepair` preserves source-backed `!`, `?!`, and ellipsis boundaries between words and at the end of the text, `AddressFactRepair` preserves source-backed address facts, `NumberEvidence` is the shared factual number evidence source used by general number repair and money repair, `SpokenDecimal` reads a decimal said in words with every word of its whole part, `SpelledNumberGrammar` limits how far one spelled-out number can run before the slower number formatter decides its value, `NumberSeparatorEvidenceRepair` owns decimal-vs-time separator preservation and keeps the separator the model chose unless the dictation shows a time or, through `NumberMeaning` in `KeyVoxLinguistics`, a value, `DictatedNumberAgreement` runs before the address, money, and number repairs and puts the dates, clock times, shared scales, and self-corrected numbers the model wrote correctly into the dictated text they compare with, `SpokenCorrections` recognizes the self-corrected ones with a clock time read as one number, `SpokenCentsAgreement` lets the rewrite decide whether a number said after an amount is its cents, `NumberEvidenceRepair` coordinates factual number preservation, `UnsupportedCurrencyEvidenceRepair` checks every number that has a currency nobody dictated and keeps the currency, with the dictated amount, only when `DictatedMoney` finds the number is money: it does not count or name something, and a word about money (`MoneyWords`) or a dictated price is in its sentence, or in the one before when the sentence of the number has no subject of its own, otherwise the dictated words return, and an amount that can only be partly read stays as the model wrote it, `DictatedCurrencyRepair` runs before the money repair and writes the dictated currency (`DictatedCurrency`) when the rewrite shows another one, `MoneyFactRepair` owns currency-specific repair with lemma-or-token currency-unit lookup, `SplitPriceRepair` joins a dictated price the model wrote as two, `MoneyDriftRepair` replaces only prices that were not dictated, after matching every number the rewrite shows with the dictated number it stands for (`SpokenNumber`, `WrittenPrice`), and changes nothing when a dictated number without a match has no single value, and `APStyleNumberRepair` owns AP-style number presentation only after factual number evidence has been repaired, with `NumeralContext` keeping the model's digits for clock times, room and road numbers, measurements, and parts of longer figures. `StyleRewritePromptLeakGuard` falls back to the base text when generated output leaks significant prompt text.
- `Core/Services/`: Paste/injection, Accessibility access requests, update/checking, and process-termination services. Paste behavior is intentionally split into `Accessibility/`, `MenuFallback/`, `Clipboard/`, `Composition/`, `Heuristics/`, and `Pipeline/` subdomains. `PasteUntouchedInsertionAuthorizer` decides whether the latest insertion may change, while `PasteUntouchedInsertionReplacer` owns exact AX target resolution, safe write strategy, verification, and caret placement. The composition coordinators resolve Mac-specific preceding/following context and delegate deterministic capitalization, leading spacing, adjacent terminal-punctuation, and trailing-separator policy to `KeyVoxTextComposition`; they do not duplicate package rules. Menu fallback removes boundary spaces from its clipboard payload, delivers leading spaces in the ordered paste sequence, and types trailing spaces only after verified paste completion so host applications cannot silently trim the shared separator. In-place updater pieces live under `AppUpdate/`, immediate process termination is centralized in `AppProcessTerminator.swift`, update feed source selection lives in `UpdateFeedConfig.swift`, and provider inference lives under `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/` and `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/`.
- `Core/Overlay/`: Floating overlay lifecycle, persistence, motion, generic standalone-pill presentation, generic audio-indicator timing/state driving, and reusable fling-impact types.
- `Views/`: Setup onboarding, first-dictation practice, settings, warnings, and presentation-only UI composition, including the proprietary logo system renderer plus separate reusable overlay-pill components.
- `Tools/`: Maintainer scripts for pronunciation resources, diagnostics, update feed helpers, and quality gates.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/common-words-v1.txt`: The everyday English words that dictionary replacement guards protect, from SCOWL 1's smallest size level; built with the pronunciation resources.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/other-words-v1.txt`: The words the lexicon lacks, such as British spellings, from SCOWL 1's larger size levels. Only matching by sound reads them, from the mapped file.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/known-words-v1.txt`: The words in everyday use that have no phonemes in the lexicon, from SCOWL 1's middle size levels. They are read from the mapped file too.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/hashed-words-v1.tsv`: Hashes of the words the lexicon leaves out, so dictionary replacement still knows them as words; built with the pronunciation resources.

### macOS Theme Ownership

- `Views/Components/MacAppTheme.swift` is the shared macOS theme surface for reusable app-window styling tokens.
- `Views/Components/UIComponents.swift` is the shared macOS typography/progress/effect surface for reusable non-branded UI primitives.
- `MacAppTheme.screenBackground` is the source of truth for the standard macOS app window background (`#1A1740` equivalent).
- Reusable settings/onboarding/update/modal styling should prefer `MacAppTheme` tokens instead of reintroducing local hard-coded indigo/background stacks.
- `Views/StatusMenuView.swift` and `Views/Warnings/*` intentionally keep separate styling and should not be folded into `MacAppTheme` unless product direction changes.

File-level ownership and locations are intentionally maintained in one place: [`CODEMAP.md`](CODEMAP.md).

### Transcription Manager Ownership

- `TranscriptionManager.swift` owns shared runtime state, dependencies, pipeline composition, initialization, and teardown. Its delivery handler hides the recording overlay from the paste-completion callback while that dictation is still the active one; pipeline completion still hides the overlay as the fallback path.
- `TranscriptionManager+Bindings.swift` owns Combine bindings from keyboard/caps-lock/model readiness into manager state, routes trigger-key events and cancellation into `DictationTriggerController`, and coordinates formatting-monitor runtime eligibility and overlay readiness.
- `SpeechModelReadinessBinding.swift` loads the active provider's model when installed model files become ready and unloads a provider whose files are gone.
- `TranscriptionManager+RecordingSession.swift` owns recording start/stop, formatting-chord recorder discard, transcription pipeline execution, paste insertion handoff, weekly word totals, and last-transcription persistence.
- `TranscriptionManager+OverlayAndDebug.swift` owns overlay hands-free visual updates, playback sound effects, and debug-only transformation-speed logging.
- `DictationDeliveryGate.swift` owns which dictation may still insert its text.
- `SpeechModelIdleRelease.swift` owns the idle delay after which the loaded Whisper model is unloaded.
- `Core/DictationTriggerController.swift` owns trigger-key press/release handling, pending-stop behavior, deferred starts, hands-free toggles, and cancellation, and calls back into `TranscriptionManager` only for recording-session commands.

### Audio Capture Contract

- `AudioDeviceManager` remains the source of truth for microphone discovery, persisted selection, and the selected capture-device UID.
- `AudioEngineInputCapture` resolves that UID to a CoreAudio device, binds it to the `AVAudioEngine` input unit, and configures output scope element 1 from the complete hardware input format before installing the tap. This prevents a multichannel interface from being reduced to an unrelated default channel before KeyVox receives audio.
- Capture behavior is device-agnostic: there are no interface names, transport assumptions, fixed channel counts, or device-specific identifiers in the capture path.
- `AudioRecorder+Streaming` sums every finite sample from every channel exposed by the selected input device into deterministic mono audio. The summed sample is clamped to the valid Float32 PCM range; KeyVox does not select, rank, or switch channels based on signal level.
- Every simultaneously active input is therefore included. KeyVox intentionally treats the selected interface as one combined microphone instead of acting as an audio-routing application.
- The combined stream is resampled to the existing mono Float32 16kHz recorder contract. Silence classification, normalization, transcription providers, and downstream text processing remain unchanged.

## Platform Compatibility

- Supported macOS range: macOS 13.5 and newer.
- KeyVox uses accessory activation policy on Ventura/Sonoma and early Sequoia builds (`< 15.6`) to avoid menu bar collision/regression behavior.
- On macOS versions where KeyVox normally has a Dock icon, `DockIconVisibilityController` may switch to accessory policy after all managed KeyVox windows are closed when `KeyVox.HideDockIconWhenAllWindowsClosed` is enabled. The Settings UI hides this option on legacy accessory-only systems.
- Parakeet provider availability is additionally runtime-gated by OS support (`macOS 14+`), and unsupported persisted selections normalize back to Whisper.
- Mac Vibes local rewrite inference requests GPU offload through `KeyVoxLocalInference`, but the package runtime only allows GPU offload on macOS Sequoia (15) and newer. macOS Ventura/Sonoma (13.5-14.x) always runs Vibes local rewrite on CPU.
- iOS also consumes `KeyVoxLocalInference`, but GPU offload remains unavailable there; the package reports CPU-only support outside macOS.

For the full file-level map, see [`CODEMAP.md`](CODEMAP.md).

## Inference Models

- KeyVox supports two on-device dictation providers on macOS:
  - `Whisper Base` (`ggml-base` + Core ML encoder bundle)
  - `Parakeet TDT v3` (manifest-backed Core ML model directory)
- KeyVox Vibes is a separate on-device rewrite runtime on macOS:
  - Base model: `Qwen2.5-0.5B-Instruct` GGUF artifact
  - Adapter package: `KeyVoxVibesAdapters`
  - Polished style maps to the polished LoRA.
  - Casual and Chill styles map to the casual LoRA.
  - Mac Vibes are free and have no trial, unlock, purchase, restore, or paywall path.
- `AppServiceRegistry` owns the host-side provider composition:
  - `WhisperService`
  - `ParakeetService`
  - `SwitchableDictationProvider`
  - one shared health-routed linguistic analyzer
  - one shared promotion center configured for the Mac audience and current app version
  - Mac Vibes local rewrite manager/inference/coordinator
- `AppSettingsStore.activeDictationProvider` is the local source of truth for the selected provider.
- `AppSettingsStore.whisperDictationLanguage` is the device-local source of truth for Whisper's configured language.
- `AppSettingsStore.ActiveDictationProvider.supportedCases()` is the UI/runtime gate for which providers can be selected on the current OS.
- Unsupported provider selections fail closed back to Whisper instead of leaving the runtime in an unavailable state.

### Dictation Language Contract

- `DictationLanguage`, `DictationLanguageDisplayNameFormatter`, and `WhisperBaseLanguageCatalog` in `KeyVoxCore` are shared across iOS and macOS. The Mac app must not maintain a separate language list.
- `KeyVoxWhisper.WhisperLanguage` owns the iterable identifiers recognized by the pinned Whisper runtime; the shared catalog derives the Whisper Base options from those identifiers.
- `AppSettingsStore.whisperDictationLanguage` persists in local UserDefaults under `KeyVox.App.WhisperDictationLanguage`, defaults to Auto Detect, and is intentionally excluded from iCloud sync so different Macs and iOS devices may keep different choices.
- Missing or unsupported stored identifiers resolve to Auto Detect. Settings writes must be validated against `WhisperBaseLanguageCatalog`.
- `AppServiceRegistry` applies the stored language when composing `WhisperService` and observes later changes. `WhisperService` also reapplies the configured identifier before each transcription request.
- `DictationPipeline` carries the provider-reported language into post-processing results and Vibes text-processing context. Initial rewrites and later latest-insertion rewrites reuse that explicit language instead of inferring one from the text.
- `Views/Settings/DictationLanguageSection.swift` uses the standard Mac `SettingsRow` plus right-side menu picker. The control displays the current selection directly; it does not use the iOS Change-button presentation.
- Parakeet TDT v3 has no native forced-language selection. Its row remains visible with a disabled Auto Detect picker and directs users to the Need Help FAQ for its supported languages.
- Switching to Parakeet does not erase the stored Whisper choice; switching back restores it.

### Linguistic Analysis Routing Contract

- `AppServiceRegistry` creates one analyzer through `LinguisticAnalyzerFactory.healthRouted` and injects it into Whisper continuation analysis, `TranscriptionPostProcessor`, and the Mac Vibes transformer.
- The native analyzer remains primary. The portable analyzer is resolved lazily from `Bundle.main.resourceURL` only after native analysis is proven unhealthy.
- Health evaluation uses the caller's requested UTF-16 range and requested features. Invalid token ranges, missing requested word boundaries, unavailable semantic features, missing grammatical-role evidence, and missing lemma evidence are unhealthy.
- Punctuation-only requested ranges are valid inconclusive results even when the surrounding string contains words; they do not trigger fallback.
- Healthy native results remain native. Inconclusive results are returned unchanged. A proven unhealthy result selects and retains the fallback route for that normalized request language when a matching fallback exists.
- The bundled fallback is currently configured for English. Both configured and requested language codes are normalized before matching; an undetermined or different language leaves the fallback unavailable.
- `averaged-perceptron-tagger-eng` and `wordnet-3.0` are app-bundle resources. Loading occurs only on first matching fallback demand, not during ordinary healthy analysis or app startup.
- `[KVXLinguistics]` diagnostics identify primary versus fallback routing, normalized language, health reason, and fallback load failure without changing the returned text.

## Mac Vibes Local Rewrite Contract

- Mac Vibes are controlled only by local Vibes AI install state and the selected Vibe style. There is no Mac paywall or entitlement branch.
- `MacVibesAccessMatrix` is the pure decision point for Settings UI:
  - not installed: show Vibes AI download content and a download action
  - downloading/installing: show progress/status and hide the style picker
  - failed: show failure content and a repair action
  - ready: show the selected Vibe and style picker
- `MacVibesAccessMatrix` must stay copy-free. It emits structural decisions only; visible strings live in the owning settings views.
- Mac settings deliberately split Vibes surfaces by concern:
  - `SettingsVibesCard` in the Style tab owns style selection, status/readiness presentation, expandable examples, and the trigger-key usage tip.
  - `SettingsVibesExamplesSection` owns the expandable example list, animated height measurement, and example-row selection behavior.
  - `SettingsVibesAIInstallCard` in the Settings/System section owns install management, delete/repair/progress/error display, and the Vibes trigger-key interactions toggle.
- The Mac Vibes intro flow is separate from Settings:
  - `MacVibesIntroController` owns one-time cold-launch eligibility after main onboarding and a completed-or-skipped first-dictation outcome, then persists the seen flag.
  - The intro must wait for the initial automatic update check; if an update is available, the intro remains suppressed until the app has updated and the post-update notice is dismissed.
  - `KEYVOX_FORCE_KEYVOX_VIBES_INTRO=1` forces repeated local presentation without clearing defaults, but it does not bypass the update-availability gate.
  - `WindowManager+VibesIntro` owns AppKit window creation, sizing, dismissal, and Style-tab handoff.
  - `MacVibesIntroWindowView` owns shared intro chrome: top close control, centered footer action, scene switching, dynamic size measurement, and the disabled `Try it` state while Vibes AI is not ready.
  - Intro scenes own only scene content; they should not reserve header/footer space or resize the NSWindow directly.
- The Mac first-dictation practice flow is separate from setup onboarding:
  - `OnboardingView` owns the welcome, language selection, and setup routes in the main onboarding window; `OnboardingSetupScreen` owns model, microphone, and Accessibility requirements.
  - The selected onboarding language is persisted to `AppSettingsStore.whisperDictationLanguage` before setup begins, and returning from setup preserves the in-progress selection.
  - `WindowManager+FirstDictationOnboarding` owns the optional post-setup first-dictation window and opens Settings after either completion or skip.
  - `AppSettingsStore.hasCompletedFirstDictation` means a real successful dictation happened; `hasSkippedFirstDictation` means the user intentionally skipped the first-dictation step.
  - `FirstDictationOnboardingFlowView` observes `TranscriptionManager.successfulDictationRevision` so repeated identical dictations still count as new events, then verifies the focused practice field contains the latest transcription.
  - `FirstDictationOptionKeyPromptView` renders from the configured trigger binding and uses `KeyboardMonitor.isTriggerKeyPressed` for the held/down visual state.
  - `KEYVOX_FORCE_ONBOARDING=1` and `KEYVOX_FORCE_FIRST_DICTATION_ONBOARDING=1` force the respective Mac onboarding windows without clearing or faking persisted completion state.
  - Scene C owns the install/download card and uses the shared labeled progress component for status and percent display.
  - Opening help from the Vibes card question-mark path starts at Scene B as standalone help: no close-header space, no X, and a `Done` footer action.

- `MacVibesCoordinator.canUseVibes` means the local Vibes AI model is installed and ready.
- `MacVibesCoordinator` passes each dictation's provider-reported language into shared output repair, and `MacDictationChangeSession` preserves it for later Vibe changes to the same untouched insertion.
- `MacVibesCoordinator.selectedVibe` resolves to `.none` while the model is missing, but the persisted selected style is not erased just because the model is unavailable.
- `MacVibesCoordinator.releasePrewarmSession(reason:)` forwards to the local transformer so prewarm work is cancelled and the local rewrite model is unloaded. It does nothing while a dictation or another transform still needs the model; that work releases the model when it finishes.
- `TranscriptionManager+Bindings` ends the Vibes claim on every return to `.idle`, so a dictation releases the model whether it delivered text, captured no speech, or was cancelled. A recording discarded by a formatting chord is the exception: it keeps the model loaded for the formatting change, which releases it.
- `DictationDeliveryGate` drops an aborted dictation whose rewrite finishes late: its text is not inserted, counted, or saved as the last transcription. Only the dictation that owns the current transcription may return `TranscriptionManager` to `.idle`, so an aborted one cannot end a newer dictation or release its model.
- The app does not prewarm Vibes AI at launch or immediately after install readiness; model loading must stay tied to user-initiated dictation or Vibe-change work.
- Starting a Vibes AI download also starts the llama.cpp runtime once in the background, without loading a model. ggml compiles its Metal kernels from source when the runtime starts and macOS keeps the result for later launches, so the first Vibe after the install does not wait for that compile. A Vibe requested meanwhile waits for the same start instead of running a second one. Launching the app with the model already installed never triggers it.
- The local inference service keeps only one model identity cached during active prewarm or generation work and unloads when that lifecycle is released or the installed model is invalidated/deleted/replaced.
- `MacLocalStyleRewriteTextTransformer` owns debug instrumentation for prewarm, missing LoRA adapters, generation metrics, and local rewrite failures.
- `KeyVoxLocalInference` owns GPU diagnostics and fallback logs. Expected behavior:
  - macOS Sequoia (15)+: automatic mode may report Metal/GPU backend when available, with CPU fallback on load/context failure, including when a longer rewrite needs a larger context
  - macOS Ventura/Sonoma (13.5-14.x): automatic mode resolves to CPU-only because platform GPU support is disabled before device enumeration
  - non-macOS platforms: CPU-only
- With every layer on an Apple silicon GPU, `KeyVoxLocalInference` guesses the whole rewrite from the dictated text and checks it in a few wide passes. The text stays the one that token-by-token decoding writes:
  - `SourceTextDraft` makes the guesses and `DraftedReplyWriter` owns the loop. A wide pass only settles choices with a clear lead. Close ones are made again with exactly the numbers of single tokens, which `SingleTokenKernels` gets from the patched llama.cpp Mac binary.
  - `LlamaBackendFunction` finds the switch in the llama library itself. Whisper exports the same ggml names, so a direct ggml call can reach whisper's copy instead.
  - `DraftingCheck` compares wide and exact passes with single tokens on the Mac's own GPU, once per launch during the first prewarm. Decoding stays token by token until it has passed, and for good if they differ more than expected or if the binary lacks the patch.
  - The prompt is read together with the first guesses, so drafted rewrites report their whole time as decode time.
  - The CPU path and Intel Macs decode one token at a time.

## Mac Runtime Flags

`MacRuntimeFlags` is the single macOS environment flag parser.

Supported flags:

- `KEYVOX_FORCE_ONBOARDING`: forces the setup onboarding window without clearing persisted completion state
- `KEYVOX_FORCE_FIRST_DICTATION_ONBOARDING`: forces the first-dictation practice window without clearing or faking first-dictation completion/skipped state
- `KEYVOX_FORCE_MIC_PICKER`: debug-only force path for the onboarding microphone picker
- `KEYVOX_FORCE_KEYVOX_VIBES_INTRO`: forces repeated local Vibes intro presentation without clearing defaults, while still respecting the update-availability gate
- `KVX_MODEL_DOWNLOAD_PREVIEW_ERROR`: debug-only model-download preview error value
- `KVX_DEBUG_LOG_RAW_TEXT`: enables raw final text in debug transformation logs when set to `1`
- `KEYVOX_USE_LOCAL_PROMOTION_MANIFEST`: debug-only; makes `PromotionCenter` read the bundled campaign manifest instead of the remote manifest, using the preview defaults namespace
- `KEYVOX_PROMOTION_PREVIEW_CAMPAIGN_ID`: debug-only; shows the campaign with that ID whenever it targets macOS, ignoring its date window and minimum app version, using the preview defaults namespace without persisting a selection
- `KEYVOX_PROMOTION_SHOW_USED`: debug-only; shows campaigns whose button was used without forgetting that they were
- `KEYVOX_PROMOTION_RESET_USED`: debug-only; forgets that the campaigns it names, separated by commas, or `all` of them, were used
- `KEYVOX_FORCE_FRESH_DICTIONARY_INSTALL`: debug-only; makes dictionary bootstrap seed the initial `KeyVox` entry, merged into existing local entries, regardless of local or shared installation history

## Mac Vibes Trigger-Key Contract

- Hold-to-dictate remains the primary trigger-key behavior.
- Vibes trigger-key interactions are an optional layer controlled by `AppSettingsStore.vibesTriggerKeyInteractionsEnabled`, persisted with `KeyVox.VibesTriggerKeyInteractionsEnabled`, and enabled by default.
- When the Vibes trigger-key interaction setting is off:
  - single-tap Vibe apply/undo is disabled
  - double-tap Vibe cycling is disabled
  - recording-start suppression/defer paths used for visible Vibe pills are disabled
  - the selected Vibe can still be applied to ordinary dictation output when set permanently in the app
- When the setting is on and Vibes are ready, quick taps are owned by `MacVibesTriggerActionController`; `MacTriggerTapClassifier` decides whether a quick tap should wait for a possible second tap or complete as a single-tap action.
- `TranscriptionManager` may defer recording start only for Vibes quick-tap handoff windows. Real dictation must not wait for a Vibe pill to clear.
- A standalone single-tap pill with no transformable text can be adopted by `OverlayManager.prepareVibePillCycleHandoff()` so the exact visible pill becomes the first cycle pill on double tap.
- `OverlayManager.showVibeCyclePill` reuses the visible primary/auxiliary cycle panel when possible, schedules animated dismissal separately from panel removal, and keeps cycle-pill positioning centered on the normal recording overlay.
- `OverlayManager.hide()` schedules the panel removal and the release of the main panel's content separately. A cycle pill shown on its own panel during a hide cancels only the removal, so the hidden recording content is still released; adopting the visible pill cancels both.
- `VibeCyclePillVisibilityController` owns the atomic cycle-pill presentation state; `VibeCyclePillOverlay` owns only rendering, entry/exit animation, and the forward flip between cycle states.
- Trigger timing comes from `KeyboardMonitor`. Once Accessibility is trusted, it runs a listen-only session event tap that records physical modifier flags-changed timestamps per key code; each `NSEvent` modifier change consumes only a recorded timestamp that matches its own event timestamp within a small tolerance, discards older unmatched entries, and otherwise falls back to the `NSEvent` timestamp. Re-enabling a tap disabled by timeout or user input clears all recorded timestamps.
- `MacTriggerTapClassifier` and `MacVibesTriggerActionController` reject negative intervals, so an out-of-order timestamp can never classify as a double tap or a quick tap.

## Mac Paragraph/List Trigger-Key Contract

- Trigger+L toggles list formatting and trigger+P toggles paragraph formatting for only the latest untouched KeyVox insertion. These actions never change the persisted paragraph/list preferences.
- Recording starts immediately on trigger-down. There is no formatting-chord delay or deferred recording start.
- `MacFormattingShortcutMonitor` recognizes physical L/P key codes for the configured left/right trigger binding and consumes both key-down and matching key-up so letters, Option characters, and Command/Control actions do not reach the focused app.
- Auto-repeat remains consumed but emits only one formatting action per physical key press. A tap disabled by timeout or user input is re-enabled.
- The event tap may start only when `AXIsProcessTrusted()` is already true. The formatting feature must not request Accessibility permission at launch or move the existing permission prompt out of the recording/onboarding permission flow.
- The formatting monitor is action-enabled only while idle or during an ordinary unlocked recording. Stopping, transcribing, and hands-free-stop flows retain their existing ownership.
- When L/P arrives during an eligible recording, the trigger interaction becomes consumed, pending Vibe tap classification is cleared, the recording is stopped and discarded without transcription or paste, and formatting runs after recorder shutdown.
- Trigger release after a consumed formatting chord cannot become a Vibe tap, recording stop, or hands-free action.
- `MacDictationChangeController` validates the latest insertion before mutation, resolves a saved deterministic source through `KeyVoxCore`, reapplies the active Vibe when available, adjusts rewritten layout for the target state, preserves all-caps display, and commits session state only after paste replacement succeeds.
- `DictationPipeline` asks `MacVibesCoordinator.requiresDeterministicVariantsForOutputProcessing` before output processing. When the selected Vibe uses a model rewrite, all four deterministic variants are built before the rewrite; otherwise the selected text is delivered first and the remaining variants are built afterward. The variant matching the active paragraph/list settings reuses the already processed text, the other variants take over any cleanup stages whose input is exactly the same, and every variant is present in the pipeline result before `MacDictationChangeController` records the insertion.
- Rendered variants are cached by deterministic state plus Vibe. If Vibes becomes unavailable, cached styled targets remain usable; an uncached styled target no-ops without clearing the active or previous Vibe.
- If no untouched insertion exists, the chord is still consumed and the pill reports the requested formatting control as off and unavailable for replacement.
- Formatting feedback uses the shared overlay pill: yellow SF Symbol means enabled, white means disabled, model-backed rendering uses the shared icon pulse, and the completed stroke starts when replacement begins rather than after post-insertion verification.

## Shared Voice-Activity Contract

Both dictation providers use the shared `KeyVoxVoiceActivity` analyzer after macOS stop-time audio acceptance:

- `KeyVoxVoiceActivity.VoiceActivityDetector` owns the actor-isolated `whisper.cpp` VAD context and loads the package-bundled `ggml-silero-v5.1.2.bin` model.
- `WhisperService+ModelLifecycle` loads the detector during Whisper warmup and releases it when Whisper unloads.
- `WhisperService+TranscriptionCore` rejects captures with no speech, uses `WhisperSpeechRangePlanner` to skip chunks without speech overlap, and compacts selected speech ranges before decoding.
- `ParakeetService+ModelLifecycle` schedules the same analyzer load during Parakeet warmup; `ParakeetService+TranscriptionCore` awaits that load, rejects a whole capture with no speech, and otherwise sends its original chunk audio to Parakeet without VAD trimming.
- Both providers pass detected speech segments to `AudioParagraphChunker` so forced long-chunk boundaries avoid active speech.
- If detector creation or analysis is unavailable, each provider continues through its existing decoder and provider-specific no-speech safeguards.
- During capture, `AudioRecorder+Streaming` feeds each converted 16kHz chunk to the recorder's own `LiveVoiceActivityDetector`, loaded on first use and reset when a recording starts. Creating the live detector limits whisper.cpp's console output to warnings and errors for the whole process, because each window's detection pass logs informational lines. `audioLevel` is the loudness level scaled by the latest speech probability, and the waveform state becomes active only when the audio is loud enough and that probability reaches `VoiceActivityConfiguration.standard.threshold`. If the detector cannot load, the meter follows loudness alone. `maxActiveSignalRunDuration` stays loudness based.
- The app target does not own a second Silero asset or host-local VAD implementation.

## Post-Processing Order

`TranscriptionPostProcessor` receives the shared health-routed analyzer from `AppServiceRegistry`; linguistic consumers within normalization and dictionary matching therefore share the same native-or-portable route for a normalized language.

1. Shared VAD rejects whole captures with no detected speech for both providers. Whisper also uses detected speech ranges to select decode input; Parakeet does not trim accepted audio.
2. `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/AudioParagraphChunker.swift` computes conservative chunk boundaries from silence windows. When a chunk still exceeds the maximum length, the forced boundary is placed outside VAD speech segments inside the allowed window (the midpoint of the latest gap between segments, or the window end when it falls outside speech), falling back to the RMS-based search only when speech covers the whole window or no speech segments were supplied.
3. The active provider (`WhisperService` or `ParakeetService`) transcribes each chunk, checks the dictionary entries against its recording, and stitches chunk text with `\n\n` when `autoParagraphsEnabled` is on (space-separated when off).
4. Early literal cleanup runs first: `EmailAddressNormalizer` repairs email literal casing/punctuation boundaries before downstream matching, then dictionary correction applies the persisted entries supplied to `DictionaryMatcher`, including dictionary-backed spoken/literal email recovery.
5. Pre-list normalization prepares deterministic structure: lightweight idiom normalization (`hole in one` -> `hole-in-one`), `ColonNormalizer`, spoken quantity grouping, and `MathExpressionNormalizer` run before list parsing so structural markers stabilize early.
6. List formatting applies numeric list rendering when confidence gates pass. A word repeated before every list number is treated as part of the marker: the spoken number-label word is removed with the markers, and any other repeated word leaves the dictation as spoken. An item may hold several sentences when the numbers around it each open a sentence and are followed by their delimiter. Everything spoken after the last number belongs to the last item, and joining words left on an item are found by word role in the dictation language.
7. Late cleanup normalizes residual model output after list rendering: `LaughterNormalizer`, `CharacterSpamNormalizer`, `AsteriskCensorshipArtifactNormalizer`, `TimeExpressionNormalizer`, `DateNormalizer`, final email boundary repair, `WebsiteNormalizer`, and `ThousandsGroupingNormalizer`.
8. Final finishers run in this order: render-mode whitespace cleanup; spoken punctuation (question mark, exclamation, period, full stop, and comma commands, spoken ellipsis commands, plural-possessive artifact repair before a terminal command, and conversion of the model's dotted-word ellipsis artifact into a period run); sentence capitalization guards (including URL/domain/email, dotted-abbreviation, and technical-token safety checks); `EllipsisContinuationNormalizer` continuation casing; terminal-time punctuation completion; `TerminalPeriodNormalizer`; `ModelEllipsisArtifactNormalizer`; and the optional `AllCapsOverrideNormalizer`.
9. Final text is inserted via the paste service. macOS resolves following-character context, selection expansion, and direct insertion against one retained AX target. An incoming model period is stripped when supported non-quote punctuation already follows, while a differing incoming question or exclamation mark replaces that following punctuation. Failed selection expansion preserves the existing punctuation. After punctuation composition, one trailing space is appended when the result would otherwise run directly into a following letter, number, or emoji.

`EllipsisContinuationNormalizer` and spoken commas lowercase the first letter of a word that continues after them unless `ContinuationCasingPolicy` keeps it: the word is a first-person pronoun form, contains internal uppercase, is spelled only with capitals in `CapitalizedSpellings`, is a name that still reads as a content word in lowercase, begins a recognized name phrase, is a dotted acronym, or begins a supplied dictionary entry. A dictation that ends with a spoken period or comma keeps that mark as spoken. `ModelEllipsisArtifactNormalizer` then removes runs of three or more ASCII periods (with an optional spaced trailing period) as model artifacts, keeping one space only when the removal would join two word characters; the single ellipsis character produced from spoken commands is not an artifact.

`TimeExpressionNormalizer` owns compact numeric time shaping. A meridiem match that continues an already colon-separated number must be ignored so input such as `810 PM` becomes `8:10 PM` exactly once, never `8:10:00 PM`. A dotted number before a part of the day becomes a time unless `NumberMeaning` reads it as the value of something.

## Dictionary Hinting and Initial Entry

- Visible, persisted dictionary entries are the only entries used for provider prompts and post-processing. `KeyVoxCore` does not merge hidden app or product vocabulary.
- `DictionaryInitialEntries.keyVox` defines the single initial entry available to platform bootstrap code. KeyVox Speak and KeyVox Vibes are not initial entries.
- `KeyVoxiCloudSyncCoordinator` persists that entry only when onboarding is incomplete and no local dictionary snapshot, synchronized dictionary payload, or shared installation history exists.
- Existing installations record the shared cross-platform installation marker without changing their dictionaries. A later installation on the other platform uses that marker to avoid inserting `KeyVox` for an existing user.
- After creation, `KeyVox` behaves like every other user entry: it is visible, editable, deletable, synchronized normally, and is not recreated after deletion.
- `DictionaryHintPromptBuilder` builds prompt text only from phrases in the supplied dictionary.
- macOS `TranscriptionManager` decides whether a capture is audio-safe for dictionary hinting through `DictionaryHintPromptGate`; `DictationPipeline` also requires the supplied dictionary to be nonempty.
- `TranscriptionPostProcessor` applies the supplied dictionary entries even when provider prompt hinting is disabled for short, silent, or otherwise unsafe captures.
- Adjacent-titlecase safety checks still guard against broad prose/name rewrites, while sentence punctuation remains a real boundary for dictionary candidates followed by titlecase text in the next sentence.
- Fuzzy single-token replacement never rewrites a token tagged as a pronoun; exact matches remain eligible.
- Single-token replacement requires lexicon pronunciation evidence: when the entry and the observed form both have pronunciations, they must be equal; when the observed form has none but the full inflected word does, that word's pronunciation may only add the inflection suffix sound to the end of the entry's pronunciation. Missing pronunciation data leaves the decision to the existing scoring.
- Multi-token standard replacement checks every changed token against its aligned entry token on its own, so an exact shared word never carries an unrelated neighbor into the entry. Their phonetic signatures must meet the scorer's minimum phonetic similarity. When both are lexicon words with different pronunciations, the observed word was said as itself unless the two pronunciations share the same consonant phonemes, differing only in vowels (an r-colored vowel counts its r), and the spellings are close (`StandardEvaluationPolicy.vowelDriftSpellingSimilarityMinimum`, counting two swapped neighboring letters as one edit). An observed word whose pronunciation is the entry word's plus one ending sound counts as the entry word, and a number word may stand in for an entry word whose pronunciation is the number's plus one ordinal ending sound.
- A number in the transcript (digits, a spelled-out cardinal, or a compact spelled cardinal) never becomes a different number. It may stand in for a non-number entry word only as a cardinal that does not count what follows: an ordinal, a window word that differs from the entry only by plurality, or a plural noun right after the window keeps the number as spoken. An ordinal still matches an entry word that names the same ordinal, where the word's pronunciation is the cardinal's plus one ending sound.
- Everyday words (`common-words-v1.txt`) give way to an entry only when it is spelled the same, is a lowercase entry pronounced the same, or is a name with the same consonants, at least three of them, and a close spelling where the surrounding words call for one (`StandardEvaluationPolicy`). Two short everyday words join into an entry only when their pronunciations hold its consonants. Two words never do when the second is the article of the noun behind them, or when both only hold the sentence together and do not spell the entry. A single long word that is another one by its sound (`LongWord`) stays here too, unless the entry has capitals inside.
- An entry of two to four words never matches words on both sides of a sentence end or line break, unless the entry has such a mark inside it. A period after an initial or a title does not end a sentence; a title is a short word that is not an everyday word and has no vowel or no phonemes in the lexicon (`DictionaryMatcher+SentenceEnds.swift`). Longer entries may, since that many matching words in a row were not said by chance.
- Words the other rules left alone become an entry they sound like (`Dictionary/SoundMatching/`, thresholds in `SoundMatchPolicy`). `WordPronouncer` gives each word its phonemes from the lexicon, or from letter-to-sound rules when it has none, and each entry several likely readings. Up to five neighboring words are compared with every entry by the cost of hearing one phoneme as another.
  - The fewer phonemes and the better known the words, the closer they must sound. Each everyday word among several raises the bar. Several everyday words never become an entry, however they sound, unless they are its own words or all but one of them. Articles, prepositions, and the like belong to the sentence: beside a known word they complete an entry only when the words sound like it without them or spell a part of it, and an article stays with the noun behind it. A name and an ordinary word beside it never become an entry of one word; a word with a capital before the ordinary word counts as a name only when it is well known (`FamiliarNames`) or a common first name (`FirstNames`). A full name stays beside a short entry of one word that has another consonant, when the entry has a capital or the first name is such a name. Several words never become an entry with more than `SoundMatchPolicy.maximumChangedConsonants` consonants heard wrong. Known words and words written in capitals were said as themselves when they have a consonant the entry lacks. A few capitals alone, and any capitals beside an entry whose letters are said one by one, must sound exactly like it. Part of a hyphenated word only becomes an entry when the lexicon does not know it and it is not in capitals. A close runner-up rejects the match unless the match sounds exactly the same. Between entries that sound equally close, the one spelled most like the heard words wins, and the text stays when that is a tie too.
  - A single word the lexicon lacks must be closer when it has a consonant missing from an entry that is a well-known name (`FamiliarNames`), when it looks like the plural of an entry, and when it is written in lowercase and the entry is an ordinary word. Beside a short entry it must sound nearly the same when a consonant, the first sound, or the number of syllables differs, or when most letters differ from an entry that is spelled the way it sounds. In a long word, a consonant that became a different one, not one made almost alike, means another word, and so does any changed consonant when the whole sounds less alike, unless both are written with the same consonants. So does a long part that is the same at one end when the rest differs by more than a whole sound (`LongWord`, `SoundDifference`). How a word without phonemes is said is a guess, so one that is a letter away from the entry, or that can be read with the same consonants and much the same vowels, is the entry misspelled. Names built on the same ending, such as those of medicines, stay apart this way without a list of them.
  - A word the lexicon has phonemes for never changes alone, except a name into a capitalized entry with the same pronunciation. Neither does an "ing" written without its "g" or a word in everyday use without phonemes, unless that is written as a name. A rare word without phonemes and two known words joined must sound closer than a word nobody knows, and stay beside a well-known name; in lowercase they also stay when they have a consonant the entry lacks. A known word written beside another capitalized word is part of somebody's name and stays, unless that word stands before it and is a title, a relative, or a day of the week (`NameTitles`), or begins the sentence and is no first name (`FirstNames`). After a comma, only a region tells that it is the name of a place (`RegionNames`). So do well-known names, alone or with everyday words, beside an entry that is another one. A name that ends in "s" is not read as a plural. Digits, contractions, abbreviations, addresses, paths, and number words the entry is not written with take no part, and neither does a word another rule corrects elsewhere in the text.
  - Words that spell part of an entry do not carry the others: known words beside them must sound close on their own, and no part of the entry may be left unsaid. Everyday words before a known word that the entry ends with must sound exactly like the rest of it. Plural and possessive endings stay, also beside an entry that ends with their sound, unless it is written with the same letters. When an ending cannot be kept, as with a plural of an entry that ends in a symbol, the text stays as heard. The symbols and apostrophes an entry is written with count as in the other rules, and words that already spell an entry in any of its forms are left alone.
  - Only English text changes. Without a known language, or with English, enough of the words must be everyday ones. Below that share, only a short text the speech engine heard as English may change, and only when all of it sounds like the entry.
- Where the engine can compare wordings, its recording has the last word (`Dictionary/RecordingCheck/`, weights and limits in `RecordingCheckPolicy`). After each chunk, and before the next one replaces its audio, the provider asks how much better or worse an entry fits than the words heard. That, the length of the entry, its spelling, and what the words are make up the evidence. Known words, a single word rather than several pieces, a single word with a capital, and names that engines know or many people have all speak against an entry, because an engine that heard such a word mostly heard it right. Both engines have their own weights: Parakeet knows little about which spelling is usual, so a similar name seems almost as likely to it as the one it heard. Entries the matcher left out have other weights than its own changes, which their sound already speaks for. An entry it left out is also never added when the recording finds it clearly less likely than the words, however long it is (`minimumDifference(for:)`), because names of the same kind often share much of their sound. Long words, in one piece or in several, never become such an entry with another number of syllables, and neither does a single word the lexicon lists; capitals and words the lexicon lacks are no exception. The entry must fit nearly as well as the words when they make up a long word that is another one by its sound (`LongWord`), when a long word was heard in pieces that lack a syllable, and when a single word was heard that the engine was sure of, since it writes names it knows right. The matcher leaves a known word inside a longer name alone, and only the recording can change it.
  - An entry that sounds somewhat like the words is added when the recording supports it, even if sound matching alone would leave them. A change the matcher would make is refused when the evidence speaks against it. An entry pronounced exactly like the words is never compared, since a recording cannot tell the two apart: the matcher decides alone whether to write it. The same goes for changes that only set capitals, spaces, or signs.
  - The additions are in all texts of the result. `DictionaryCheckFindings` travels with it. For a text of one chunk it holds what the matcher still has to change, so the cleanup takes that over instead of working it out again. Several chunks are gone through again as one text, because what a word becomes can depend on words of another chunk, and a refusal holds only for the place it was made at. So a text the recording decides nothing about changes exactly as it does without the check.
  - The check must not be felt beside the transcription. Only words that sound somewhat like an entry are looked at, which takes longer the more entries there are, and most entries are settled by what the model answered while it transcribed. Only the rest make the model run again, those that are promising enough and the ones with the most evidence first, and for no more than a share of the steps the transcription took (`RecordingCheckPolicy.maximumStepCount`). What is left then is decided by the text alone.
  - The engine keeps its answers only when there are entries to check (`keepsRecording` in the package parameters), and they are freed with the recording's handle once the chunk is checked, cancelled, or unloaded.
  - Nothing changes when the engine cannot compare: another language than English, an empty dictionary, hints in use, a Parakeet model or runtime without likeliest tokens, or audio the engine no longer holds. Whisper only remembers the last window of a recording longer than 30 seconds, so earlier words of such a chunk are not compared.
- Split-join correction never consumes a neighboring word when either token already matches the candidate exactly. Fuzzy split joins are rejected across sentence or clause punctuation followed by whitespace; only an exact joined dictionary form may merge across that boundary, and dotted forms without whitespace are not boundaries.
- Anchored stylized split-join tails accept phonetic-only similarity only when both phonetic signatures meet a minimum length, and possessive split-join forms keep their suffix for short stems when the joined form matches a single-token entry exactly.
- Entries of more words than `DictionaryMatcher.maximumScoredTokenCount` are not scored. `DictionaryLongEntryIndex` finds them by the sounds of their first two words, and every word must then be the entry's word, have the same pronunciation, or, when a pronunciation is missing, be a close misspelling of it. Of several entries that fit, the one closest to the text wins. A number in the entry also matches in its other spelling. The words may not run across a sentence end unless the entry does.
- `DictionaryEntrySymbols` holds the symbols an entry is written with. Symbols already written next to the words are replaced together with them, so they are never doubled, closing punctuation is also taken after a space, and the different forms of a mark, like curly and straight quotes, count as the same. Symbols that are read aloud, like a plus sign, must be in the text. Other symbols may be missing, except where the heard words are the entry's own ordinary word or are ordinary short words: those need the symbols, the entry's own capitals in the middle of a sentence, or single letters and digits that spell exactly the entry. An article before a number or a capital letter is not one of them. A leading symbol right after a letter or digit is part of a longer name.
- Several words that already read like an entry are kept from every other entry that would replace a part of them, unless it also reaches beyond them and differs from the text only in capitals.
- An entry with an apostrophe inside a word is indexed with its words whole and split there. The form that the text's tokens would have is matched like any entry. The other form needs an apostrophe in the text, the entry's letters, or the single letter next to its apostrophe.
- Letters without a Unicode decomposition match their plain spelling, and straight and typographic apostrophes match each other. `DictionaryStore` compares saved entries with `DictionaryTextNormalization.duplicateEntryKey`, which keeps those spellings apart, so loading or syncing never drops one of two saved entries.
- A single letter followed by a word (spaced or hyphenated) joins into a single-token entry only when the letter is pronounced like the part of the entry before the spoken word: when the lexicon has pronunciations for both, they must be equal. Missing pronunciation data leaves the decision to the existing scoring.
- Merged-token recovery requires lexicon pronunciation evidence: when pronunciations exist for the observed token and every candidate token, the observed pronunciation must equal the candidate pronunciations joined with `PronunciationLexicon.phonemeSeparator`. Missing pronunciation data leaves the decision to the existing scoring.

## Model Management

- macOS model installation is model-aware rather than provider-hard-coded.
- `KeyVoxModels.WhisperBaseModelArtifact` is the shared source of truth for the Whisper Base revision, filename, download URL, and SHA-256 value. The Mac catalog adds its Core ML encoder artifact, pinned to the same revision and SHA-256 value as iOS, and host-owned install layout.
- `KeyVoxModels` also exposes streaming SHA-256 verification without owning download or installation state; `ResumableFileDownload` uses it to check every downloaded file, while installed-model validation keeps its host-side path.
- `Core/ModelDownloader/DictationModelCatalog.swift` is the source of truth for:
  - model IDs
  - install layouts
  - remote artifact metadata
  - required byte estimates
- Current install layouts:
  - `Whisper Base` uses the legacy/rooted Whisper layout under `Models/whisper`
  - `Parakeet TDT v3` uses a manifest-backed subdirectory layout under `Models/parakeet`
  - `KeyVox Vibes AI` uses a manifest-backed rewrite layout under `Models/rewrite/qwen2-5-0-5b-instruct`, with staging under `Models/rewrite/.staging/qwen2-5-0-5b-instruct`
- `Core/ModelDownloader/InstalledDictationModelLocator.swift` owns:
  - rooted install resolution
  - one-time legacy Whisper migration into `Models/whisper`
  - fast readiness checks for hot paths
  - strict manifest-backed validation for staged/promoted installs
- `Core/ModelDownloader/ModelDownloader.swift` publishes per-model install state and enforces a single active download at a time.
- Dictation and Vibes AI downloads check free space before any request, through the one provider in `Core/ModelDownloader/ModelDownloader+Validation.swift`. It takes the larger of the important-usage and plain capacities, because the first reads zero on volumes other than the startup data volume. Vibes AI requires the model's size, less what an interrupted download already saved; unknown free space does not block a download.
- `Core/Downloads/ResumableFileDownload.swift` downloads every dictation and Vibes model file:
  - bytes are written straight to a `.partial` file in the model's staging folder, and the next attempt asks the original address for the bytes after them, so an expired signed link never blocks it
  - when the server refuses to continue, sends the whole file instead, or the joined bytes fail their checksum, the same attempt downloads that file from the start
  - one attempt asks for a file at most twice, so a file that is always wrong fails instead of repeating
  - any HTTP error reply fails the download, and only a file that matches its SHA-256 value reaches its staged destination
  - a dropped connection keeps the partial file, while a partial file that cannot be written or read is removed, which also frees a full disk
- A failed dictation download stops the remaining files and keeps staged and partial ones. The next attempt skips finished files, continues partial ones, starts its progress from what is already there, and subtracts it from the free-space requirement.
- Partial and staged files last until the app quits: launch clears them, so an abandoned download frees its space and a changed catalog never meets older bytes. Deleting a model and failing to install a complete download also clear them.
- Whisper Base is staged like the other models and only moves into `Models/whisper` when both of its files are complete; the weights move last because their presence marks it as installed.
- Dictation checksums, archive extraction, and install validation run off the main thread.
- `App/AppServiceRegistry.swift` supplies downloader `postInstallPreparation` so `WhisperService.preloadIfNeeded()` runs after a Whisper Base install and `ParakeetService.preloadIfNeeded()` runs after a Parakeet install, instead of loading on the first trigger press. A Parakeet install fails when its model does not load. If the installed model is not the active provider's, it unloads again after that load.
- Only the active provider keeps its model in memory. At launch an installed but inactive model stays unloaded; `SwitchableDictationProvider.replaceActiveProvider` unloads the previous model and starts loading the new one as soon as the user switches.
- Speech-model warmup must not block the main actor or app launch. `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/SpeechModelLoadQueue.swift` runs blocking VAD-detector and Whisper model loads one at a time on a dedicated serial queue.
- `WhisperService.warmup()` schedules one warmup task that loads the detector before the model, because the detector initializes the shared Whisper runtime first. Only the current warmup handle may install its result, and it never replaces an already loaded detector or model. `unloadModel()` cancels pending warmup.
- A Whisper transcription request schedules warmup when needed and awaits it inside the transcription task before applying the configured language and dictionary prompt; a request cancelled during that wait finishes without decoding.
- Parakeet keeps its model warmup on its own detached task and loads its VAD analyzer through `SpeechModelLoadQueue`; transcription awaits both before decoding.
- `Core/Transcription/SpeechModelIdleRelease.swift` unloads Whisper after five idle minutes. Parakeet stays loaded, because it holds little memory and its first run after a load reads model files from disk. Dictation state changes, installs, and provider switches restart the delay, time asleep does not count toward it, and a delay that ends while a dictation, latest-insertion change, model load, or download is running starts over instead of unloading.
- `TranscriptionManager.startRecording()` calls `prepareForDictation()` once capture has started. For a released Whisper model it loads the model and runs it once on silence while the user speaks, because the first run after a load is slower than later ones; a recording that ends during the load skips that run. A released model is still installed: readiness checks look at installed files, never at whether a model is in memory.
- `App/AppServiceRegistry.swift` does not retain a Vibes readiness prewarmer; an already-installed or newly reinstalled Vibes model must not load until dictation or a Vibe-change transform requests it. It connects the start of a model download to `MacLocalRewriteInferenceService.prepareRuntime()`, which loads no model.
- `Views/Settings/SettingsView+DictationModels.swift` is the release-facing `Active Model` settings surface for install, removal, progress, and provider switching.
- `Views/Settings/DictationLanguageSection.swift` is the attached model-language surface and owns the Mac picker presentation plus provider-specific explanatory copy.
- `Views/Settings/SettingsVibesCard.swift` is the Style-tab Vibes surface for style selection, readiness/status, examples, and style-card download/repair/progress affordances.
- `Views/Settings/SettingsVibesAIInstallCard.swift` is the Settings/System Vibes AI management surface for install, removal, progress, repair, and the trigger-key interactions toggle.
- `Core/Transcription/TranscriptionManager+RecordingSession.swift` persists the last successful final transcription to `UserDefaultsKeys.App.lastTranscription` for the Settings Home tab.
- `Core/Transcription/TranscriptionManager+RecordingSession.swift` also marks the first-dictation completion flag after successful normal dictation and asks popup eligibility to re-run when that first completion happens outside the first-dictation window.

## Promotion Campaign Contract

- `AppServiceRegistry` creates `PromotionCenter` with the Mac audience, current app version, shared defaults, and runtime-selected bundled or remote manifest source.
- `KeyVoxPromotions` owns manifest decoding, remote retrieval, cached and bundled fallback, platform/version/date eligibility, choosing the leading campaign, and persisted state.
- The manifest is read leniently: a campaign that cannot be read or fails validation drops alone, and unreadable optional parts (icon, sharing, one language's translation) fall back instead of dropping the campaign; a `showWhile` that cannot be read drops its campaign.
- A campaign's button is a web page or a named app screen, and a campaign shows only while its `showWhile` facts hold. The Mac reports no app screens or facts, so only web campaigns without conditions reach it.
- A campaign with `hideAfterAction` stops showing once its button is used; `MacPromotionCard` reports the use through `MacPromotionCarousel` to `PromotionCenter.recordAction(forCampaignID:)`. A `dismissible` campaign's card shows a close button in its corner, which sinks the card toward its bottom edge and fades it, then hides the campaign the same way through `PromotionCenter.dismissCampaign(withID:)` while the carousel settles on the neighboring card.
- `PromotionCenter.campaigns` lists every campaign the user can browse and `PromotionCenter.currentCampaign` is the one that leads: the first campaign the user can make go away (a close button, or a button that hides it) leads, in manifest order; once only lasting campaigns are left, they take turns leading, passing the turn on each cold launch, when a new `PromotionCenter` starts with a turn saved by an earlier launch; nothing passes it while the app runs. `MacPromotionCarousel` shows them, opening on the leading campaign, and views do not duplicate campaign selection rules.
- A refresh updates the repository cache for a later center initialization; the current center keeps the campaign selected from its startup manifest.
- Preview configuration uses a separate defaults namespace so preview selection does not mutate production campaign state.
- Campaigns may carry `localizations` keyed by language code. `MacPromotionCard` shows `PromotionCampaign.copy(forLanguage:)` for the app's current language and falls back to the base wording; app versions that predate the field ignore it.

## Update Feed and Release Checks

`Core/Services/AppUpdateService.swift` is the prompt/check orchestration source-of-truth, with `Core/Services/UpdateFeedConfig.swift` owning which GitHub repository feed is used.

- Reads latest release metadata from GitHub Releases.
- Resolves the tracked feed through `UpdateFeedResolver`, allowing an optional local owner/repo override without changing tracked defaults.
- Normalizes release tags such as `v1.2.3` to `1.2.3`.
- Uses a summarized release-notes preview (summary section when present, else truncated body text).
- Parses release metadata into an installable zip path vs manual-only fallback.
- Enforces host allowlist checks before opening release links or downloading install assets.
- Treats manual checks differently from automatic prompts: status-menu checks reopen the prompt flow even if the user previously pressed `Later` in the same session.
- Publishes whether the first automatic update check completed and whether the current version has an available update so cold-launch one-time UI can avoid appearing in front of update flows.

## In-Place Updater

KeyVox now supports an in-place GitHub Releases updater on macOS.

- Automatic checks still surface a lightweight update prompt first.
- Installable releases require both a `KeyVox-<version>.zip` asset and `keyvox-update-manifest.json`.
- The prompt CTA opens a dedicated updater window instead of sending users to the browser.
- The updater downloads the zip, verifies SHA-256, extracts the staged app, validates bundle identity, and verifies Apple trust before launch handoff.
- Final app replacement is performed by `Resources/updater.sh` after the main app exits.
- The updater only performs in-place installation from `/Applications`; if needed, KeyVox first copies itself into `/Applications`, relaunches, and resumes the updater flow automatically.
- On the first successful launch after update, KeyVox can present a dedicated post-update notice window.

### Updater Runtime Split

The updater is intentionally separated by concern:

- `Core/Services/AppUpdateService.swift`
  release discovery from the resolved feed, session snooze behavior, and prompt construction
- `Core/Services/AppUpdateLogic.swift`
  pure release parsing, version comparison, and host allowlist helpers
- `Core/Services/UpdateFeedConfig.swift`
  tracked feed defaults plus local override resolution
- `Core/Services/UpdatePromptPresenting.swift`
  prompt UI abstraction boundary used by the service
- `Core/Services/AppUpdate/`
  install pipeline pieces (`AppReleaseInfo`, manifest loading, download transport, checksum verification, extraction, bundle verification, install launch, cleanup, launch notice handling)
- `Views/UpdatePromptOverlay.swift`
  lightweight update-available prompt window
- `Views/Updates/`
  dedicated updater window, release-notes card, and post-update notice UI
- `App/WindowManager+Updates.swift`
  updater/post-update window lifecycle, centering, and floating-window presentation

### Release Packaging Contract

The updater expects a release zip and manifest that match the shipped app metadata.

- Zip asset name:
  `KeyVox-<version>.zip`
- Manifest asset name:
  `keyvox-update-manifest.json`
- Manifest fields:
  `version`, `assetName`, `sha256`, `byteSize`, `bundleIdentifier`, `minimumSupportedMacOS`
- Packaging helper:
  `build/build_release.sh`

`build/build_release.sh` assumes maintainers already exported a signed/notarized `.app` from Xcode. The script verifies the exported app, creates the release zip, and writes the updater manifest into `build/Release/`.

### Local Override Workflow

Maintainers can override the update feed locally without changing tracked defaults.

- Override file path:
  `~/Library/Application Support/KeyVox/update-feed.override.json`
- Helper script:
  `Tools/UpdateFeed/configure_local_feed.sh`
- Example template:
  `Tools/UpdateFeed/update-feed.override.example.json`

## Localization Contract

KeyVox for Mac ships in English (the development language), German (`de`), Spain Spanish (`es`), Latin American Spanish (`es-419`), France French (`fr`), and Canadian French (`fr-CA`). The project's `knownRegions` lists all six. As on iOS, every `es` entry also has an `es-419` entry with Apple's Latin American wording where the regions differ, such as `Configuración del Sistema` and `Elementos de inicio`, and every `fr` entry has an `fr-CA` entry with no space before `?` and `!` and Apple's Canadian names, such as `Réglages système` and `courriel`.

- `Resources/Localizable.xcstrings` holds the app text and `Resources/InfoPlist.xcstrings` holds the microphone permission prompt, plus the app name and copyright Xcode extracts from the Info.plist, marked not to translate so Xcode builds leave the catalog unchanged. The Mac project does not use synchronized folders, so both catalogs are registered as app target resources in `KeyVox.xcodeproj`.
- Shared package text comes from the package catalogs described in the iOS engineering notes (KeyVoxCore, KeyVoxStyleRewrite, KeyVoxWhisper, KeyVoxParakeet).
- SwiftUI `Text` literals carry a translator `comment:`; every other user-visible string, including `*Copy` enum values, menu items, overlay pill text, warnings, update prompts, and `.help` tooltips, is created with `String(localized:comment:)`. Copy stays beside the view that renders it.
- Identifiers, raw values, keys, logs, menu titles matched in other apps (`PasteMenuScanner`), and text compared in code are never localized. `SettingsTab.title` and `DictionarySortMode.title` carry translated names while their raw values stay identifiers, and the onboarding model step disables its button from download state, not from its title.
- Brand names stay English (KeyVox, KeyVox Vibes, Vibes, Polished, Casual, Chill, Whisper, Parakeet). License text in the Legal window stays English.
- Mac-only system names use the macOS wording in each language: the catalog entry for the Accessibility step's Open Settings button names System Settings.
- Percentages use `.formatted(.percent…)` so spacing follows the user's language. Approximate download sizes live in `ApproximateDownloadSize` and are written with `.formatted(.byteCount(style: .file, allowedUnits: .mb))`, so units follow the user's language.
- Settings menu pickers that show a translated selection use `menuPickerWidth(fitting:minimumWidth:)`, so they keep their 160-point width and widen only when the selected title needs more room. Single-line titles that must not wrap, such as sidebar items and the first dictation title, stay on one line instead of truncating.
- Kanit has no narrow no-break space (U+202F), which French number and file-size formatting uses. Formatted counts and sizes shown in the app font pass through `AppTypography.fontSupportedSpacing(_:)`, which swaps in the regular no-break space.
- Vibes rewrites English dictation only. `StyleRewriteStyle.languageSupportNote` is the single source of the English-only note, shown in the Style examples and on the first page of the Vibes introduction window.
- Command-line `xcodebuild` does not update catalogs; run `xcrun xcstringstool sync <catalog> --stringsdata <files>` with the app target's `Objects-normal` output. Translations not reviewed by a native speaker are stored with the `needs_review` state and still ship.

## Testing and Quality Gates

- App tests:
  `xcodebuild -project macOS/KeyVox.xcodeproj -scheme "KeyVox DEBUG" -configuration Debug -destination 'platform=macOS' -enableCodeCoverage YES CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -resultBundlePath /tmp/keyvox-tests.xcresult test`
- All package tests, as CI runs them, `KeyVoxLinguistics` and `KeyVoxPredictiveKeyboard` optimized:
  `Tools/Quality/run_package_tests.sh`
- One package's tests:
  `cd Packages/<package> && swift test --scratch-path /tmp/<package>-test-clean`
- Suites a set of changed files can affect, which decides the suites CI runs for a pull request:
  `git diff --name-only --no-renames origin/main | Tools/Quality/changed_areas.sh`
- Core coverage gate:
  `Tools/Quality/check_core_coverage.sh /tmp/keyvox-tests.xcresult`
- Coverage markdown summary:
  `Tools/Quality/coverage_summary.sh /tmp/keyvox-tests.xcresult`
- KeyVoxCore JSON coverage gate:
  `Tools/Quality/check_keyvoxcore_coverage.sh <coverage-json-path>`
- KeyVoxCore JSON coverage summary:
  `Tools/Quality/keyvoxcore_coverage_summary.sh <coverage-json-path>`

## Tooling

- Tooling guide:
  `Tools/README.md`
- Frontmost-app AX diagnostics:
  `Tools/ExploreAX.swift`
- Multi-app AX diagnostics:
  `Tools/ExploreAXApps.swift`
- Paste signal probe harness:
  `Tools/ExplorePasteSignal.sh`
- AX notification observer for paste debugging:
  `Tools/ObservePasteAXNotifications.swift`
- Pronunciation pipeline/regeneration scripts:
  `Tools/Pronunciation/*`
- Update-feed local override helper:
  `Tools/UpdateFeed/configure_local_feed.sh`
- Release zip + manifest packaging helper:
  `build/build_release.sh`

### Integration-Only Exclusions

- Audio capture hardware/runtime integration paths
- Global keyboard hook behavior
- Overlay window rendering/interaction details; pure overlay state machines such as Vibe pill presentation remain unit-testable

These remain integration/manual-test territory by design.

## Pronunciation Pipeline

- `KeyVoxPronunciation` in `KeyVoxLinguistics` supplies the lexicon and phonetic encoder to Core and the notices to Settings. Runtime resources:
  `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/`
- Lexicon build script:
  `Tools/Pronunciation/build_lexicon.sh`
- Letter-to-sound rules, learned from the lexicon's phoneme rows and the same on every run:
  `Tools/Pronunciation/train_letter_sounds.py`
- Source/checksum lock:
  `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/sources.lock.json`
- Source/license verification:
  `Tools/Pronunciation/verify_licenses.sh`
- Quality gates:
  `Tools/Pronunciation/benchmarks/run_quality_gates.sh`

## Contributor Notes

- Keep behavior/motion constants close to owning logic.
- Keep branded visual tuning inside branded view files.
- `Views/Components/LogoBarView.swift` is the only branded Mac logo file and owns only standalone/recording logo presentation; it does not own temporary pill copy or rendering.
- `Views/Components/WaveBarsView.swift` owns only the stepping and pixel placement of a row of bars. The standalone logo's shape, colors, ripple values, and step interval stay in `LogoBarView`; do not drive that motion from SwiftUI state, which evaluates and draws the logo again on every step.
- `Views/Components/OverlayPillView.swift` owns neutral pill layout, common metrics, state, and completion animation; injected feature views own their icons and copy.
- `Views/Components/OverlayPillProcessingIcon.swift` owns the shared two-layer processing pulse and keeps its duplicated decorative glow inaccessible; `VibePillView` and `MacFormattingPillView` provide feature-specific icon content and idle presentation.
- `Views/Components/MacFormattingPillView.swift` owns formatting titles, SF Symbols, enabled colors, and feature-specific spacing.
- `Views/Components/SelectedVibeLabel.swift` owns the small recording-time selected Vibe label. It stays separate from `RecordingOverlay` so the label cannot push or resize the logo panel.
- `Views/Components/MacAppTheme.swift` is the shared non-branded macOS theme file for app-window surfaces; keep generic window/theme tokens there rather than scattering repeated values across settings/onboarding/update views.
- `Views/Components/UIComponents.swift` is the shared non-branded home for typography/effect/progress primitives; keep those generic building blocks there rather than re-declaring them in feature views.
- Do not route `Views/StatusMenuView.swift` or `Views/Warnings/*` through `MacAppTheme` unless the product explicitly wants those surfaces visually unified with the main app windows.
- `Views/RecordingOverlay.swift` is a thin overlay shell. Generic timing/metering state belongs in `Core/Overlay/AudioIndicatorDriver.swift`, not in the branded renderer.
- `AudioIndicatorDriver.timelineState` is deliberately not published. `LogoBarView` reads it inside its display-synced `TimelineView`, so driver ticks never rebuild the overlay and the indicator has one redraw clock.
- `Views/Components/OverlayPillOverlay.swift` is the generic standalone-pill visibility shell; `Views/VibePillOverlay.swift` retains only Vibe cycle presentation and flip behavior.
- `Core/Services/Paste/PasteService.swift` owns latest untouched insertion verification/replacement for Mac Vibes and deterministic formatting changes. Change controllers should ask PasteService whether a replacement is safe instead of reconstructing host text themselves.
- `Core/Services/Paste/PasteService.swift` applies shared trailing-separator policy after terminal-punctuation composition and records the latest insertion only after the complete payload, including any required trailing space, has been delivered.
- `Core/Services/Paste/Composition/PasteTerminalPunctuationCoordinator.swift` owns Mac-specific following-character lookup and guarded AX selection expansion for the same target passed directly to the injector; it returns that following character for trailing-separator composition, while punctuation classification and the preserve/replace decision remain package-owned.
- `Core/Services/Paste/MenuFallback/PasteMenuFallbackCoordinator.swift` keeps trailing spaces out of the clipboard payload and types them only after paste completion is verified. It retries that trailing-space delivery once, treats an unverified trusted paste as incomplete for this purpose, and does not authorize later latest-insertion changes when the full payload was not delivered.
- `Core/Services/Paste/MenuFallback/PasteMenuFallbackExecutor.swift` waits for an app's text elements to appear before a menu paste, because accessibility trees can load late. Apps that draw their own text never expose any, so after a full wait finds nothing it remembers the reported focused element and the searched processes, and searches once without waiting while both stay the same. A different focused element (which includes another window or a relaunched app), a different process list, a focus that can be verified, or any text element found makes the next empty search wait again. An app that reports no focused element always gets the full wait. When nothing confirms a paste whose wait was skipped, the coordinator makes up for that wait before reporting a failure: text elements that appeared in the meantime confirm the paste if they hold the text in front of the caret or change like any others, and the delivery check still has the last word.
- `Core/Services/Paste/MenuFallback/PasteDeliveryCheck.swift` decides whether a menu or Command-V paste arrived when the target shows no text that could prove it. It combines who read the dictated text from the clipboard with what had the keyboard focus. A read by any other app, such as a clipboard manager, never counts as success, and a paste the target never asked for fails even in an app with a paste trust rule.
- `Core/Services/Paste/Clipboard/PasteClipboardReadSession.swift` learns about those reads by offering the text already on the clipboard again as a promise. The content, types, and change count stay the same, and the plain text is put back when the check ends. Promised text is served on the main thread, so the paste and every Accessibility call to the target app during a check must run on another thread.
- `Core/Services/Paste/Accessibility/PasteTargetFocusReader.swift` separates readable text fields from hidden input fields, pages, and drawn surfaces. An empty field counts as readable if `PasteFieldVisibility` finds that it can show text, so a field that refuses the text fails. Only a hidden field passes text on to content the app draws itself. Chromium browsers read the clipboard once themselves on every paste, so content without readable text must account for a second read.
- Firefox reports only the page while a field that was focused before accessibility started has the keyboard. Nothing then tells a page that took the text from a visible field that refused it, so a paste into such a page is confirmed only when one of its fields holds the text.
- `Core/Services/Paste/MenuFallback/PasteTerminalInputMonitor.swift` confirms a paste into a terminal app from the pseudoterminals it holds, because a tab whose program has ended still reads the clipboard. A session received the text when the app handled at least that many bytes and either a program read input, no program wrote output, or the app moved by exactly the size of the text. `PasteTerminalSessionReader.swift` finds those sessions, including the ones held by helper processes.
- `Core/Services/Paste/MenuFallback/PasteInsertionComparator.swift` is the single comparison of a text element before and after a paste. An element whose state did not change is never proof, even when the dictated words already stood in front of the caret.
- `Core/Services/Paste/Accessibility/PasteUntouchedInsertionAuthorizer.swift` is the state owner for latest-insertion authorization. It captures and invalidates the token, verifies live app and AX context, and advances successful replacements only within the same target lineage.
- `Core/Services/Paste/Accessibility/PasteUntouchedInsertionToken.swift` is the immutable authorization record. It binds the latest insertion to its original PID, AX element, target range, and selection snapshot; focus, caret/selection, target-range, or process changes invalidate eligibility.
- `Core/Services/Paste/PasteService.swift` accepts an optional main-actor completion that runs after the asynchronous insertion, recovery start, and clipboard-restore scheduling finish, and immediately for empty text.
- `Core/Services/Paste/Accessibility/PasteAXInspector.swift` treats a newline reported by AX immediately after the caret as authoritative range evidence for text-before-caret context; the trailing-value newline fallback may only add evidence when the range after the caret is not a newline.
- `Core/Services/Paste/Accessibility/PasteCaretText.swift` keeps composition fast in large documents, where part of the work happens on the main thread. It passes on the complete text within `completeTextLength` of the caret. Beyond that, text before the caret must reach back through two words that follow whitespace, and text after it is only shortened, at a whitespace, when the next word is plain: letters and numbers with at most one closing punctuation mark. Link detection weighs text far beyond a link, so any other next word keeps the complete text. It only processes text already read: every paste step still reads the target itself, because focus, selection, or text may have changed.
- `Core/Services/Paste/Accessibility/PasteUntouchedInsertionReplacer.swift` newline-normalized target recovery also ignores invisible Unicode format characters, but only at the expected text's line-break boundaries; everywhere else candidate text must still match exactly.
- `Core/Services/Paste/Clipboard/PasteFailureRecoveryCoordinator.swift` completes recovery from either its own key monitors or `KeyboardMonitor.commandVPressedSignal`, which the listen-only event tap publishes for Command-V key-downs; both sources share one debounced handler and only act while recovery is active.
- `Core/Services/Paste/Accessibility/PasteAccessibilityInjector.swift` must keep self-targeted AX writes on the main thread, but must not use an unbounded cross-thread `DispatchQueue.main.sync`; the current contract returns fallback on timeout so paste recovery can proceed.
- `Core/Services/AccessibilityAccessRequester.swift` is the only place that asks macOS for Accessibility access, and `WindowManager+AccessibilityGuide.swift` is the only caller. Before macOS 27.3 the system prompt leads people to System Settings. Starting in macOS 27.3 the system shows that prompt only to apps with the `com.apple.developer.assistive-technology` entitlement, so KeyVox opens the page itself, named System & App Protection Override, and shows the Accessibility guide beside it.
- People can also allow only specific apps on that page, which makes `AXIsProcessTrusted()` true, so onboarding completes its Accessibility step from `hasAccessToAllApps`. That check needs macOS 27.3 and its SDK; older systems and builds made with an older SDK fall back to the plain trust check, which must pass no options because macOS 26 crashes on a dictionary without the prompt option.
- The Accessibility guide closes when all apps are allowed or System Settings quits. The page's list does not accept dropped apps, so the guide sends people to its add button. The request normally lists KeyVox under Recently Requested in that menu; `AccessibilityRecentRequests` reads the same stored list, and when KeyVox is missing or the list cannot be read, the guide offers the app icon to drag into the Choose App picker instead.
- The Choose App picker is wider than the System Settings window and moves to the modal window level while System Settings is active. The guide therefore stays clear of every System Settings window, shares that level while System Settings is active, and returns to the normal level right above System Settings when another app is active.
- Quoted System Settings labels in the guide are the names macOS uses in each language. When Apple renames one, update every language in the catalog.
- `Core/Services/AppProcessTerminator.swift` is the only helper for intentional immediate app termination after updater handoff or resume-after-move relaunch; keep termination policy out of updater views and app entry-point branching.
- `Core/Vibes/MacVibesAccessMatrix.swift` stays the pure Mac Vibes settings decision surface. Do not add entitlement, trial, purchase, restore, or paywall branches to Mac Vibes.
- Mac Vibes settings copy belongs beside the view that renders it: `SettingsVibesCardCopy`, `SettingsVibesExamplesCopy`, and `SettingsVibesAIInstallCardCopy`. Do not move user-facing copy into `MacVibesAccessMatrix`.
- `Core/Vibes/MacLocalRewriteInferenceService.swift` stays the Mac-local composition point for model URL, adapter URL, and GPU offload mode. Platform GPU eligibility belongs in `KeyVoxLocalInference`, where it is already logged and tested.
- Generic reusable indicator models (`AudioIndicatorPhase`, `AudioIndicatorSignalState`, `AudioIndicatorSample`, `AudioIndicatorTimelineState`) should stay neutral and non-branded.
- `Core/Overlay/OverlayTypes.swift` should remain the neutral home for reusable fling-impact models instead of folding those shapes into panel or physics files.
- Keep the macOS iCloud settings sync split intact: `KeyVoxiCloudSyncCoordinator` owns dictionary/settings convergence, while `WeeklyWordStatsCloudSync` owns weekly usage only.
- `KeyVoxiCloudSyncCoordinator` treats local dictionary timestamps as local data only when `DictionaryStore.persistedSnapshotModifiedAt` proves a dictionary file was loaded. Without a persisted local snapshot, a restored modified-at value cannot push empty local state over the cloud snapshot, live cloud dictionary changes apply without a timestamp comparison, and an incoming cloud dictionary is written to local storage even when its entries already match memory.
- Keep the dictation-language preference device-local; do not add it to `KeyVoxiCloudSyncCoordinator` or another cross-device payload.
- Prefer deterministic pure helpers for unit-test coverage.
- Preserve behavior when doing structural refactors unless explicitly changing product behavior.

## Change Tracking

- `ENGINEERING.md` captures stable contracts and system behavior, not per-commit file churn.
- Use Git history (commits/PRs/tags) and release notes for detailed change logs.
- Keep this doc updated only when architecture, invariants, or operational/testing policy changes.
