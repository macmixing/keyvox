# KeyVox iOS Code Map
**Last Updated: 2026-12-07**

## Project Overview

KeyVox iOS ships as six cooperating targets:

- The containing app owns onboarding, settings, dictation model lifecycle, local Vibes model lifecycle, bundled Vibes adapter lookup, local style rewrite inference, PocketTTS voice installs, copied-text playback, hosting the Speak AU extension and the in-process synthesis it falls back to, microphone capture, interrupted-capture recovery, session policy, weekly stats, iCloud sync, and the SwiftUI shell.
- The keyboard extension owns the visible custom keyboard, the letter, number, and symbol pages, full/compact key modes, the split keyboard on an open foldable's inner display, the selected keyboard theme's key colors, letter-page typing with suggestions and autocorrection, the typing memory it learns from the user's typing, the emoji page and emoji search, warm/cold app handoff, copied-text speak transport, text insertion, warning-toolbar presentation, Vibes selection/status UI, latest-insertion editability tracking, and keyboard-only interaction behavior. For model-backed Vibes rewrites, it requests work from the containing app instead of loading the local rewrite model itself. When the app is neither warm nor in front it records a dictation itself through a web view with nothing to see and hosts the Transcription AU extension that transcribes it; no model loads in the keyboard's process.
- The Transcription AU extension runs the shared dictation pipeline for a dictation the keyboard records without the containing app: the selected provider, post-processing, the dictionary, and the KeyVox Vibes rewrite, on the models installed in the App Group container. It shows no interface and installs nothing.
- The Speak AU extension runs PocketTTS synthesis for the containing app's copied-text playback out of the app's process, on the GPU model set only, so synthesis keeps the GPU while the app is in the background; the app keeps playback. It shows no interface and installs nothing.
- The share extension owns shared text/URL/PDF extraction, OCR for shared images and rendered PDF pages, TTS request handoff to the main app, and visual feedback during share processing.
- The widget extension owns the Live Activity and Dynamic Island presentation plus the stop-session App Intent.

Shared speech and text behavior lives in `../Packages/KeyVoxCore`, including `DictationPipeline`, provider seams, dictation-language metadata and Whisper configuration, provider-specific voice-activity use, deterministic paragraph/list state resolution and text shaping, dictionary persistence primitives, model-artifact cleanup, guarded compact-time/date/math normalization, and post-processing order. The lower-level provider wrappers live in `../Packages/KeyVoxWhisper` and `../Packages/KeyVoxParakeet`; the shared Silero model and detectors live in `../Packages/KeyVoxVoiceActivity`; both providers use its detector, and the live meter uses its live detector.
Shared linguistic contracts, native analysis, portable analysis, health evaluation, and fallback routing live in `../Packages/KeyVoxLinguistics`. The containing app owns the portable linguistic resources and injects one analyzer into every app-side consumer; the keyboard transports language context but does not load the analyzer resources.
The local PocketTTS runtime now lives in `../Packages/KeyVoxTTS`.
Keyboard typing prediction, autocorrection, swipe typing's decoding and gesture gate, held-key characters, smart quotes, and typing memory live in `../Packages/KeyVoxPredictiveKeyboard`; the emoji catalog, search, Frequently Used ranking, suggestion-bar emoji, and two-person skin tones live in `../Packages/KeyVoxEmoji`. Among the shipping targets only the keyboard extension links these two packages; the containing app owns only the keyboard settings that steer them and the typing-memory reset.
Keyboard theme identifiers and per-platform key palettes, swipe trail styles included, live in `../Packages/KeyVoxKeyboardThemes`; the containing app stores the selected theme and the keyboard extension colors its keys from it.

The current default runtime flow is:

1. On first launch, the app routes through onboarding instead of dropping directly into tabs.
2. The setup screen lets the user work through model download and microphone access in parallel, but keeps the Dictation Shortcut guide and keyboard setup gated until both prerequisites are complete.
3. After the Dictation Shortcut guide, the keyboard language step sets the keyboard's languages and layouts; moving on to keyboard enablement records a pending keyboard-tour handoff, and the app resumes into the keyboard tour once the keyboard is enabled in Settings.
4. The keyboard tour autofocuses a text field, waits for the KeyVox keyboard to be shown, and only enables completion after the first non-empty tour transcription completes.
5. Finishing the keyboard tour completes onboarding directly; there is no separate customize-app screen on the current branch.
6. After onboarding, the main app shell owns ongoing model management, style/settings changes, weekly usage, and session controls.
7. When the user taps the mic in the keyboard extension, the extension hands the dictation to the app when the app is in front and waits for it to report the recording started. Otherwise it uses warm Darwin signaling when the app holds a warm session. Otherwise it records the dictation itself and has the Transcription AU extension transcribe it, with no app switch and no Live Activity, and falls back to the cold URL launch if any step of that fails or Full Access is off. The user may instead invoke the Toggle Dictation App Shortcut to start or stop the same shared recording without foregrounding KeyVox.
8. On the warm and cold-launch paths the containing app records and processes audio, runs the shared dictation pipeline with the provider-reported language code, and publishes `recordingStartFailed`, `transcribing`, `transcriptionReady`, or `noSpeech` back through the App Group bridge. `recordingStartFailed` reports an actual recorder startup error. Published results carry the utterance ID and selected style identifier so later keyboard changes bind only to the matching latest-utterance artifact. A visible KeyVox keyboard inserts successful results, while the bundled shortcut workflow copies returned text and posts the completion notification. For a dictation recorded in the keyboard, the Transcription AU extension runs the same pipeline and publishes the same transcript record, latest-dictation artifact, and weekly word count.
9. The app optionally rewrites the post-processed base text through the local Vibes model and LoRA adapter selected by the current Vibe, preserving the dictation language for linguistic output repair and later artifact-scoped rewrites.
10. The extension resolves preceding and following host-text context, delegates leading spacing, capitalization, adjacent terminal-punctuation, and trailing-separator policy to `KeyVoxTextComposition`, and performs the resulting insertion or punctuation replacement through the iOS document proxy.
11. Later keyboard long presses may restyle or revert only the latest untouched KeyVox insertion: Vibes changes use a rewrite request answered by the containing app while its session is running and by the Transcription AU extension otherwise, paragraph/list changes use persisted deterministic artifact variants, and Caps Lock swaps between the inserted text and the preserved pre-Caps selected output. If the local Vibes model is missing, keyboard Vibes taps do not cycle styles and instead route the user into the app-owned Vibes install/trial flow.
12. When the user triggers copied-text playback, the containing app owns PocketTTS synthesis, which runs in the hosted Speak AU extension and falls back to the app's own runtime, explicit model load/unload lifetime, deterministic playback preparation, replay caching, and pause/resume/stop transport state.
13. If the user keeps the session active, the Live Activity coordinator mirrors session state and weekly-word updates into the widget extension.
14. When Compact Keys is available, a long press on `#+=` replaces the first two symbol rows with a shorter two-row keyboard; the keyboard-symbol key restores the full layout.
15. The keyboard waits for the host to hand over the focused field's document state, reads the field's text traits narrowed by the user's keyboard settings, and opens on the letter page, on the number pad in a numbers-only field except on the full-width iPad keyboard, or, when the field or the Open on 123 setting prefers numbers, on the number page; the bottom row and return key take the keys the field's keyboard and return key types ask for.
16. On the full keyboard's letter page, taps, text changes, word boundaries, and suggestion taps run through the shared `PredictiveTypingSession`; the suggestion bar takes the toolbar accessories' place while the field allows predictions and holds letters, and the dictation accessories return while dictating, in Compact Keys, on the symbol pages, and until the user changes the latest untouched dictation.
17. The emoji key opens the emoji page in the key grid's place; its search field starts an emoji search over the letter keys that makes the keyboard taller until done is tapped or the keyboard goes away.

## Architecture

- **`KeyVox iOS/`**: app lifecycle, grouped app composition/routing/integration surfaces, onboarding state, app haptics, App Store review requests, keyboard typing settings and the typing-memory reset, App Group storage, iCloud sync, reusable resumable download transport, dictation model background downloads, local Vibes model download/validation, bundled Vibes adapter lookup, app-owned local style rewrite inference, PocketTTS install ownership, runtime ownership with the Speak AU host and its in-process fallback, audio capture, transcription/session management, KeyVox Vibes app wiring, Live Activity coordination, and the SwiftUI shell.
- **`KeyVox Keyboard/`**: custom keyboard controller, presentation-scoped keyboard view lifecycle, toolbar modes, copied-text speak transport, keyboard playback pause/resume/stop controls, key grid UI with letter, number, and symbol pages, multi-finger key handling, held-key character popups, delete repeat, letter-case shift state, field typing traits, prediction coordination and the suggestion bar, persisted typing memory, the emoji page and emoji search, full-access instructional surface, live indicator rendering, keyboard theme application, display-specific key sizing, host-app launch handoff, dictation recorded in the keyboard through a web view and transcribed by the hosted Transcription AU extension, haptics, cursor trackpad behavior, and platform-owned insertion coordination.
- **`KeyVox Transcription AU/`**: the Transcription AU extension: its entry point and message-only Audio Unit, the composition root for its process, and the session that runs one keyboard dictation through the app's own dictation sources.
- **`KeyVox Speak AU/`**: the Speak AU extension: its entry point and message-only Audio Unit, the message channel, and the synthesis service that owns its process's PocketTTS runtime.
- **`KeyVox Widget/`**: ActivityKit/WidgetKit surface for the lock screen and Dynamic Island, plus the stop-session App Intent.
- **`../Packages/KeyVoxCore/`**: shared dictation pipeline, provider seams, dictation-language values/display names, the Whisper Base language catalog and service configuration, provider-specific VAD coordination, deterministic paragraph/list state and variant handling, dictionary store, post-processing order, model-artifact cleanup, audio-file loading, packaged pronunciation/file-type resources, guarded compact-time/date/math normalization, silence heuristics, and list formatting behavior.
- **`../Packages/KeyVoxLinguistics/`**: linguistic provider contracts, native and portable analyzers, UTF-16 token/range models, feature availability, language normalization, analysis-health evaluation, and lazy health-based fallback routing.
- **`../Packages/KeyVoxModels/`**: shared Whisper Base artifact identity and streaming model-file checksum verification used by the app-owned installer.
- **`../Packages/KeyVoxState/`**: shared observable-state boundary that preserves Combine behavior on Apple platforms.
- **`../Packages/KeyVoxPromotions/`**: campaign manifest loading, eligibility, selection, persistence, and published campaign state.
- **`../Packages/KeyVoxClips/`**: UI-independent KeyVox Clips rules: the clip model, its 12 shapes and 8 colors, the starred-clip order, where a dragged clip lands in a list (`ClipReorderLanding`), automatic shape and color assignment for a new clip, and the starred-clips snapshot format, which also carries Scratch's text, with package tests.
- **`../Packages/KeyVoxSync/`**: the KeyVox database, its storage, and iCloud sync: the one shared data layout (versioned `KeyVoxData` model with the `Scratch` and `Clip` entities and their record classes, each record stamped with the layout version it was written with), the main container the app always uses, persistent history merging with a saved token, the 30-day history purge, and the separate iCloud container that runs while the network is reachable, with package tests.
- **`../Packages/KeyVoxVoiceActivity/`**: shared Silero model, VAD protocol/configuration, actor-isolated detector, live detector for the live meter, and speech-runtime bridge.
- **`../Packages/KeyVoxPredictiveKeyboard/`**: UI-independent typing prediction and correction for each bundled typing language, built on a bundled AOSP LatinIME native target with KeyVox ranking: the shared `PredictiveTypingSession`, `PredictionComputer`, noisy-channel and missing-space correction, completions, next-word and sentence-opener suggestions, swipe typing (the bundled swipe model's inference, the lexicon-constrained word search over the bundled dictionary and the user's own words, and the tap-versus-swipe gate), personal vocabulary, typing memory and its file, held-key characters and popup layout, smart quotes, bundled language data, and package tests; its `KeyVoxTypingLanguageCatalog` product lists the bundled typing languages and the letter layouts each offers without loading them, for hosts that do not type, such as the containing app; its `KeyVoxTypingSimulation` product types planned taps through the typing session on the KeyVox letter page's key frames, for `Tools/KeyVoxTypingHarness` and the package's typing regression check (`Tests/KeyVoxPredictiveKeyboardTests/Fixtures/typing_regression`).
- **`../Packages/KeyVoxEmoji/`**: UI-independent emoji catalog in the system emoji keyboard's categories and order, emoji search, Frequently Used ranking, suggestion-bar emoji by word, two-person skin tones, bundled emoji data, and package tests.
- **`../Packages/KeyVoxKeyboardThemes/`**: UI-independent keyboard theme identifiers with their saved-value fallback, the per-platform theme catalog, each theme's light and dark key palette and swipe trail style, and package tests.
- **`../Packages/KeyVoxTextComposition/`**: platform-neutral leading-capitalization, leading-spacing, quotation-mark context, sentence-boundary, adjacent terminal-punctuation, and trailing-separator policy used immediately before insertion.
- **`../Packages/KeyVoxWhisper/`**: local `whisper.cpp` wrapper package consumed through the shared `WhisperService`, including request parameters and snapshots, compute policy, encoder configuration, segments, and iterable language identifiers.
- **`../Packages/KeyVoxParakeet/`**: local Parakeet runtime package with a public backend seam and the Core ML backend used by the iOS app.
- **`../Packages/KeyVoxTTS/`**: PocketTTS runtime actor, its warm-up, Core ML inference helpers, tokenizer support, text normalization, chunk planning, audio-frame streaming contract with each frame's chunk compute, and package tests for deterministic text preparation behavior.
- **`../Packages/KeyVoxLocalInference/`**: llama.cpp-backed local GGUF inference package with chat-template formatting, optional LoRA adapter attachment, quiet llama logging, cancellation, greedy decoding, token accounting, and opt-in live model tests.
- **`../Packages/KeyVoxVibesAdapters/`**: bundled KeyVox-trained LoRA adapter resources and typed adapter catalog used by the app's local Vibes model manager.
- **`../Packages/KeyVoxStyleRewrite/`**: reusable dictation style transform package, style request construction, token-aware chunk planning, model-response orchestration, output repair, Chill heuristic formatting, latest-utterance artifact models, and package tests for transform behavior.
- **`KeyVoxiOSTests/`**: deterministic tests for onboarding state, keyboard-tour routing, settings persistence, KeyVox Vibes artifact persistence, iCloud sync, weekly stats, model lifecycle, copied-text playback policy and lifecycle, the Speak AU fallback and frame coding, model download recovery, microphone permission handling, text input helpers, letter-case shift state, word deletion, typing-memory reset, emoji page and search geometry, cursor-trackpad behavior, and transcription/session orchestration.
- **`iOS/Docs/`**: iOS-local source of truth. `CODEMAP.md` tracks file ownership; `ENGINEERING.md` tracks invariants, contracts, and operational policy.

## Contributor Notes

- Keep iOS-only platform behavior inside the iOS targets. Shared dictation processing and dictionary logic belong in `KeyVoxCore`; shared editor-adjacent composition policy belongs in `KeyVoxTextComposition`.
- Keep the keyboard extension thin. It should transport commands, render keyboard UI, insert final text, and perform artifact-scoped Vibes changes only for untouched KeyVox insertions by asking the containing app to rewrite; it must not become an alternate owner of dictation recording, app onboarding, local rewrite model loading, or broad arbitrary host-text transformation.
- Keep typing prediction, correction, and typing-memory rules in `KeyVoxPredictiveKeyboard`, and emoji data, search, and ranking rules in `KeyVoxEmoji`. The keyboard's `Core/Prediction/` and `Core/Emoji/` files adapt those packages to the document proxy, threads, App Group storage, and keyboard geometry rather than re-implementing their rules.
- Keep app-extension and app-widget contracts centralized in `KeyVoxIPCBridge`; do not duplicate App Group keys, timestamps, or Darwin notification names.
- Keep onboarding state separate from settings state. `OnboardingStore` is the routing owner for onboarding progress and launch flags.
- Keep the keyboard root layout stable. The warning toolbar is intentionally layered as an overlay instead of participating in the main keyboard stack layout.
- Update [`ENGINEERING.md`](ENGINEERING.md) whenever lifecycle rules, IPC contracts, onboarding routing, Live Activity behavior, or model recovery behavior change.

## Directory Index

This is the curated iOS structure map, including the direct shared package dependency.

```text
iOS/
├── CHANGELOG.md
├── Docs/
│   ├── CODEMAP.md
│   └── ENGINEERING.md
├── KeyVox iOS.xcodeproj/
├── KeyVox iOS.xctestplan
├── app-update-policy.json
├── KeyVox iOS/
│   ├── App/
│   │   ├── AppReview/
│   │   │   ├── AppReviewRequestCoordinator.swift
│   │   │   ├── AppReviewRequestPolicy.swift
│   │   │   └── AppReviewRequestStore.swift
│   │   ├── AppUpdate/
│   │   │   ├── AppUpdateConfiguration.swift
│   │   │   ├── AppUpdateCoordinator.swift
│   │   │   ├── AppUpdatePolicy.swift
│   │   │   ├── AppUpdateService.swift
│   │   │   └── AppVersion.swift
│   │   ├── Clips/
│   │   │   ├── ClipColor+SystemColor.swift
│   │   │   └── ClipRowLook.swift
│   │   ├── Composition/
│   │   │   ├── AppServiceRegistry.swift
│   │   │   ├── DictationLinguisticAnalyzer.swift
│   │   │   └── SharedPaths.swift
│   │   ├── Feedback/
│   │   │   ├── AppHaptics.swift
│   │   │   ├── AppHapticsDecisions.swift
│   │   │   └── CopyFeedbackController.swift
│   │   ├── Integration/
│   │   │   ├── TranscriptionAUContract.swift
│   │   │   ├── SpeakAUContract.swift
│   │   │   ├── SpeakAUFrameCoding.swift
│   │   │   ├── KeyVoxIPCBridge.swift
│   │   │   ├── KeyVoxIPCBridge+Clips.swift
│   │   │   ├── KeyVoxTTSRequest.swift
│   │   │   ├── KeyVoxKeyboardBridge.swift
│   │   │   ├── KeyboardTypingMemoryLocation.swift
│   │   │   ├── KeyboardTypingMemoryReset.swift
│   │   │   ├── KeyboardTypingMemoryResetScope.swift
│   │   │   └── KeyboardWarmStartPolicy.swift
│   │   ├── KeyboardLanguages/
│   │   │   ├── AppSettingsStore+KeyboardTypingLanguages.swift
│   │   │   ├── KeyboardBundledLetterLayouts.swift
│   │   │   ├── KeyboardBundledTypingLanguages.swift
│   │   │   ├── KeyboardLetterLayoutName.swift
│   │   │   ├── KeyboardTypingLanguageName.swift
│   │   │   └── KeyboardTypingLanguageSelection.swift
│   │   ├── KeyboardToolbar/
│   │   │   ├── KeyboardToolbarButton.swift
│   │   │   ├── KeyboardToolbarButton+Catalog.swift
│   │   │   ├── KeyboardToolbarButtonGroup.swift
│   │   │   ├── KeyboardToolbarDrop.swift
│   │   │   ├── KeyboardToolbarEditor.swift
│   │   │   ├── KeyboardToolbarEffects.swift
│   │   │   ├── KeyboardToolbarGalleryFilter.swift
│   │   │   ├── KeyboardToolbarGallerySearch.swift
│   │   │   ├── KeyboardToolbarLayout.swift
│   │   │   ├── KeyboardToolbarLayout+Moves.swift
│   │   │   ├── KeyboardToolbarLayout+Placement.swift
│   │   │   ├── KeyboardToolbarLayoutStorage.swift
│   │   │   ├── KeyboardToolbarMessage.swift
│   │   │   └── KeyboardToolbarNewButtons.swift
│   │   ├── KeyVoxSpeak/
│   │   │   ├── KeyVoxSpeakIntroController.swift
│   │   │   ├── KeyVoxSpeakReinvitePolicy.swift
│   │   │   ├── SpeakClipboardPasteboard.swift
│   │   │   ├── SpeakClipboardReader.swift
│   │   │   ├── TTSAudioShareController.swift
│   │   │   └── TTSPurchaseController.swift
│   │   ├── Promotions/
│   │   │   ├── IOSPromotionFact.swift
│   │   │   ├── IOSPromotionScreen.swift
│   │   │   └── IOSPromotionScreenOpener.swift
│   │   ├── KeyVoxVibes/
│   │   │   ├── KeyVoxVibesAccessMatrix.swift
│   │   │   ├── KeyVoxVibesIntroController.swift
│   │   │   ├── KeyVoxVibesPurchaseController.swift
│   │   │   ├── KeyVoxVibesTrialPolicy.swift
│   │   │   └── KeyVoxVibesTrialRemainingTimeFormatter.swift
│   │   ├── Lifecycle/
│   │   │   ├── AppDelegate.swift
│   │   │   ├── AppFirstLaunchStore.swift
│   │   │   ├── AppSceneDelegate.swift
│   │   │   └── KeyVoxiOSApp.swift
│   │   ├── LiveActivity/
│   │   │   ├── KeyVoxSessionLiveActivityAttributes.swift
│   │   │   └── KeyVoxSessionLiveActivityCoordinator.swift
│   │   ├── Onboarding/
│   │   │   ├── OnboardingDownloadNetworkMonitor.swift
│   │   │   ├── OnboardingKeyboardAccessProbe.swift
│   │   │   ├── OnboardingKeyboardTourState.swift
│   │   │   ├── OnboardingMicrophonePermissionController.swift
│   │   │   ├── OnboardingSetupState.swift
│   │   │   ├── OnboardingStore.swift
│   │   │   └── RuntimeFlags.swift
│   │   ├── Page/
│   │   │   └── PageFont.swift
│   │   ├── PageStorage/
│   │   │   ├── AppDatabase.swift
│   │   │   ├── ClipStore.swift
│   │   │   ├── ClipsKeyboardHandoff.swift
│   │   │   └── ScratchStore.swift
│   │   ├── Presentation/
│   │   │   ├── AppActionButtonPresence.swift
│   │   │   ├── AppDevice.swift
│   │   │   ├── AppForegroundWindow.swift
│   │   │   ├── AppHingePresence.swift
│   │   │   ├── AppReviewRequestBlockingPreference.swift
│   │   │   ├── ApproximateDownloadSize.swift
│   │   │   ├── AppTypography.swift
│   │   │   ├── InlineWarningRules.swift
│   │   │   ├── KeyboardObserver.swift
│   │   │   ├── KeyVoxSpeakFlowRules.swift
│   │   │   ├── SetupVideoCaption.swift
│   │   │   └── SpeakAnywhereSetupFlowRules.swift
│   │   ├── Purchases/
│   │   │   └── StoreUnlockStore.swift
│   │   ├── Routing/
│   │   │   ├── AppLaunchRouteStore.swift
│   │   │   ├── KeyVoxURLRoute.swift
│   │   │   └── KeyVoxURLRouter.swift
│   │   ├── Shortcuts/
│   │   │   ├── BundledShortcutInstaller.swift
│   │   │   ├── DictationShortcutInstaller.swift
│   │   │   ├── DictationShortcutSettingsOpener.swift
│   │   │   ├── DictationShortcutSetupIntroController.swift
│   │   │   ├── KeyVoxSpeakShortcutIntent.swift
│   │   │   ├── KeyVoxSpeakShortcutsProvider.swift
│   │   │   ├── ShortcutDictationCoordinator.swift
│   │   │   ├── ShortcutSpeakCoordinator.swift
│   │   │   ├── SpeakAnywhereSetupController.swift
│   │   │   ├── SpeakAnywhereSetupPresence.swift
│   │   │   ├── SpeakAnywhereShortcutInstaller.swift
│   │   │   └── ToggleKeyVoxDictationIntent.swift
│   │   ├── Stats/
│   │   │   └── WeeklyWordStatsStore.swift
│   │   └── iCloud/
│   │       ├── AppSettingsStore.swift
│   │       ├── KeyVoxPlaybackVoice.swift
│   │       ├── PageLookCloudSetting.swift
│   │       ├── PageLookStore.swift
│   │       ├── UserDefaultsKeys.swift
│   │       ├── WeeklyWordStatsCloudSync.swift
│   │       ├── CloudSyncCoordinator.swift
│   │       ├── KeyVoxiCloudKeys.swift
│   │       └── KeyVoxiCloudPayloads.swift
│   ├── Core/
│   │   ├── Audio/
│   │   │   ├── AudioBluetoothRoutePolicy.swift
│   │   │   ├── AudioCaptureTuning.swift
│   │   │   ├── LiveInputSignalState.swift
│   │   │   ├── LiveInputSignalState+IPC.swift
│   │   │   ├── AudioRecorder.swift
│   │   │   ├── AudioRecorder+AudioSessionActivation.swift
│   │   │   ├── AudioRecorder+Session.swift
│   │   │   ├── AudioRecorder+StopPipeline.swift
│   │   │   ├── AudioRecorder+Streaming.swift
│   │   │   └── StoppedCaptureProcessor.swift
│   │   ├── Downloads/
│   │   │   ├── ResumableDownloadTaskDescriptor.swift
│   │   │   ├── ResumableDownloadTransport.swift
│   │   │   ├── ResumableDownloadTransport+Lifecycle.swift
│   │   │   └── ResumableDownloadTransport+SessionDelegate.swift
│   │   ├── Extensions/
│   │   │   └── String+NilIfEmpty.swift
│   │   ├── ModelDownloader/
│   │   │   ├── DictationModelCatalog.swift
│   │   │   ├── InstalledDictationModelLocator.swift
│   │   │   ├── ModelBackgroundDownloadCoordinator.swift
│   │   │   ├── ModelBackgroundDownloadCoordinator+State.swift
│   │   │   ├── ModelBackgroundDownloadCoordinator+Transport.swift
│   │   │   ├── ModelBackgroundDownloadCoordinator+TransportDelegate.swift
│   │   │   ├── ModelBackgroundDownloadJob.swift
│   │   │   ├── ModelBackgroundDownloadJobStore.swift
│   │   │   ├── ModelDownloadBackgroundTasks.swift
│   │   │   ├── ModelInstallManifest.swift
│   │   │   ├── ModelInstallState.swift
│   │   │   ├── ModelManager.swift
│   │   │   ├── ModelManager+InstallLifecycle.swift
│   │   │   ├── ModelManager+Support.swift
│   │   │   └── ModelManager+Validation.swift
│   │   ├── LocalRewriteModel/
│   │   │   ├── InstalledLocalRewriteModelLocator.swift
│   │   │   ├── LocalRewriteBackgroundDownloadCoordinator.swift
│   │   │   ├── LocalRewriteBackgroundDownloadCoordinator+DownloadState.swift
│   │   │   ├── LocalRewriteBackgroundDownloadCoordinator+Transport.swift
│   │   │   ├── LocalRewriteBackgroundDownloadCoordinator+TransportDelegate.swift
│   │   │   ├── LocalRewriteBackgroundDownloadJob.swift
│   │   │   ├── LocalRewriteBackgroundDownloadJobStore.swift
│   │   │   ├── LocalRewriteModelCatalog.swift
│   │   │   ├── LocalRewriteModelInstallManifest.swift
│   │   │   ├── LocalRewriteModelInstallState.swift
│   │   │   ├── LocalRewriteModelManager+BackgroundLifecycle.swift
│   │   │   └── LocalRewriteModelManager.swift
│   │   ├── TTS/
│   │   │   ├── AudioModeCoordinator.swift
│   │   │   ├── InProcessPocketTTSEngineRuntime.swift
│   │   │   ├── PocketTTSAssetLocator.swift
│   │   │   ├── PocketTTSBackgroundDownloadCoordinator.swift
│   │   │   ├── PocketTTSBackgroundDownloadCoordinator+DownloadState.swift
│   │   │   ├── PocketTTSBackgroundDownloadCoordinator+RateLimit.swift
│   │   │   ├── PocketTTSBackgroundDownloadCoordinator+Scheduling.swift
│   │   │   ├── PocketTTSBackgroundDownloadCoordinator+Transport.swift
│   │   │   ├── PocketTTSBackgroundDownloadCoordinator+TransportDelegate.swift
│   │   │   ├── PocketTTSBackgroundDownloadJob.swift
│   │   │   ├── PocketTTSBackgroundDownloadJobStore.swift
│   │   │   ├── PocketTTSEngine.swift
│   │   │   ├── PocketTTSEngineRuntime.swift
│   │   │   ├── PocketTTSInstallManifest.swift
│   │   │   ├── PocketTTSModelCatalog.swift
│   │   │   ├── PocketTTSModelManager+BackgroundLifecycle.swift
│   │   │   ├── PocketTTSModelManager+InstallLifecycle.swift
│   │   │   ├── PocketTTSModelManager+RemovedVoices.swift
│   │   │   ├── PocketTTSModelManager+Support.swift
│   │   │   ├── PocketTTSModelManager.swift
│   │   │   ├── SpeakAU/
│   │   │   │   ├── FallbackPocketTTSEngineRuntime.swift
│   │   │   │   ├── SpeakAUClient.swift
│   │   │   │   ├── SpeakAUConnection.swift
│   │   │   │   ├── SpeakAUError.swift
│   │   │   │   ├── SpeakAUPocketTTSRuntime.swift
│   │   │   │   └── SpeakAUStreamCancellation.swift
│   │   │   ├── TTSEngine.swift
│   │   │   ├── TTSPreviewPlayer.swift
│   │   │   ├── TTSReplayCache.swift
│   │   │   ├── TTSShareableAudio.swift
│   │   │   ├── TTSShareableAudioFile.swift
│   │   │   ├── TTSSystemPlaybackController.swift
│   │   │   ├── TTSManager/
│   │   │   │   ├── TTSManager.swift
│   │   │   │   ├── TTSManager+AppLifecycle.swift
│   │   │   │   ├── TTSManager+AudioSharing.swift
│   │   │   │   ├── TTSManager+BackgroundSpeedLoss.swift
│   │   │   │   ├── TTSManager+Loudness.swift
│   │   │   │   ├── TTSManager+Playback.swift
│   │   │   │   ├── TTSManager+Prewarm.swift
│   │   │   │   ├── TTSManager+RuntimeUnload.swift
│   │   │   │   ├── TTSManager+State.swift
│   │   │   │   ├── TTSManager+SystemPlayback.swift
│   │   │   │   ├── TTSManagerPolicy.swift
│   │   │   │   └── TTSPlaybackProgress.swift
│   │   │   └── TTSPlaybackCoordinator/
│   │   │       ├── TTSPlaybackCoordinator.swift
│   │   │       ├── TTSPlaybackCoordinator+AudioSessionActivation.swift
│   │   │       ├── TTSPlaybackCoordinator+AudioSessionOrder.swift
│   │   │       ├── TTSPlaybackCoordinator+BackgroundSpeedLoss.swift
│   │   │       ├── TTSPlaybackCoordinator+ComputeRunway.swift
│   │   │       ├── TTSPlaybackCoordinator+FadeOut.swift
│   │   │       ├── TTSPlaybackCoordinator+LiveSeek.swift
│   │   │       ├── TTSPlaybackCoordinator+Lifecycle.swift
│   │   │       ├── TTSPlaybackCoordinator+Loudness.swift
│   │   │       ├── TTSPlaybackCoordinator+Progress.swift
│   │   │       ├── TTSPlaybackCoordinator+ReplaySeek.swift
│   │   │       ├── TTSPlaybackCoordinator+Scheduling.swift
│   │   │       ├── TTSPlaybackCoordinator+SeekTransition.swift
│   │   │       ├── TTSPlaybackCoordinatorBufferingPolicy.swift
│   │   │       ├── TTSComputeRunwayPolicy.swift
│   │   │       ├── TTSLiveSeekPolicy.swift
│   │   │       ├── TTSLiveSeekTimeline.swift
│   │   │       ├── TTSPlaybackLoudness.swift
│   │   │       ├── TTSSeekHandover.swift
│   │   │       ├── TTSSeekTransition.swift
│   │   │       ├── TTSSynthesisComputeCosts.swift
│   │   │       └── TTSSynthesisComputeMeter.swift
│   │   ├── StyleRewrite/
│   │   │   ├── LocalRewriteInferenceService.swift
│   │   │   ├── LocalStyleRewriteTextTransformer.swift
│   │   │   ├── StyleRewriteLatestArtifactStore.swift
│   │   │   └── StyleRewritePipelineCoordinator.swift
│   │   └── Transcription/
│   │       ├── DictationService.swift
│   │       ├── InterruptedCaptureRecovery.swift
│   │       ├── InterruptedCaptureRecoveryStore.swift
│   │       ├── SessionPolicy.swift
│   │       ├── TranscriptionCommandResult.swift
│   │       ├── TranscriptionManager.swift
│   │       ├── TranscriptionManager+InterruptedCaptureRecovery.swift
│   │       └── TranscriptionManager+SessionLifecycle.swift
│   ├── Info.plist
│   ├── KeyVoxiOS.entitlements
│   ├── PrivacyInfo.xcprivacy
│   ├── Resources/
│   │   ├── AppShortcuts.xcstrings
│   │   ├── Assets.xcassets/
│   │   ├── DictationShortcutSetup/
│   │   │   ├── ActionButtonDemoHandoff.mov
│   │   │   ├── ActionButtonDemoPaste.mov
│   │   │   ├── ActionButtonIntro.mov
│   │   │   ├── ActionButtonSettings.mov
│   │   │   ├── ActionButtonShortcutOption.mov
│   │   │   ├── ActionButtonShortcutSelection.mov
│   │   │   ├── AddShortcutPage.mov
│   │   │   ├── ShortcutHero.mov
│   │   │   └── ShortcutHeroGlow.mov
│   │   ├── InfoPlist.xcstrings
│   │   ├── Kanit-Light.ttf
│   │   ├── Kanit-Medium.ttf
│   │   ├── KeyVoxProducts.storekit
│   │   ├── KeyVoxSpeak/
│   │   │   └── PasteFromOtherApps.mov
│   │   ├── KeyboardLanguages/
│   │   │   └── LanguageSwitchHint.mov
│   │   ├── Localizable.xcstrings
│   │   ├── Onboarding/
│   │   │   ├── EnableKeyboard.mov
│   │   │   └── KeyVoxKeyboardSelection.mov
│   │   ├── ReturnToHost.mov
│   │   ├── Shortcuts/
│   │   │   ├── Speak Anywhere.shortcut
│   │   │   └── Toggle KeyVox Dictation.shortcut
│   │   ├── SpeakAnywhereSetup/
│   │   │   ├── SpeakAnywhereActionButtonIntro.mov
│   │   │   ├── SpeakAnywhereActionButtonShortcutSelection.mov
│   │   │   └── SpeakAnywhereAddShortcutPage.mov
│   │   ├── TTSVoicePreviews/
│   │   └── keyvox.icon/
│   ├── Views/
│   │   ├── AppRootView.swift
│   │   ├── ContainingAppTab.swift
│   │   ├── MainTabDeletionConfirmation.swift
│   │   ├── MainTabView.swift
│   │   ├── ReturnToHostAdaptiveLayout.swift
│   │   ├── ReturnToHostLayoutMetrics.swift
│   │   ├── ReturnToHostSideBySideLayout.swift
│   │   ├── ReturnToHostView.swift
│   │   ├── SettingsTabView/
│   │   │   ├── DictationSettingsCopy.swift
│   │   │   ├── DictationSettingsView+General.swift
│   │   │   ├── DictationSettingsView+Model.swift
│   │   │   ├── DictationSettingsView.swift
│   │   │   ├── KeyboardLanguageSwitchVideo.swift
│   │   │   ├── KeyboardLanguagesCard.swift
│   │   │   ├── KeyboardLanguagesScreen.swift
│   │   │   ├── KeyboardLanguagesSettingsContent.swift
│   │   │   ├── KeyboardLanguagesSettingsCopy.swift
│   │   │   ├── KeyboardLanguagesSettingsView.swift
│   │   │   ├── KeyboardLayoutsCard.swift
│   │   │   ├── KeyboardSettingsCopy.swift
│   │   │   ├── KeyboardSettingsSection.swift
│   │   │   ├── KeyboardSettingsView.swift
│   │   │   ├── KeyVoxSpeakSettingsCopy.swift
│   │   │   ├── KeyVoxSpeakSettingsView+SpeakAnywhere.swift
│   │   │   ├── KeyVoxSpeakSettingsView+Timeout.swift
│   │   │   ├── KeyVoxSpeakSettingsView+Voices.swift
│   │   │   ├── KeyVoxSpeakSettingsView.swift
│   │   │   ├── SettingsDestination.swift
│   │   │   ├── SettingsRow.swift
│   │   │   ├── SettingsTabView+About.swift
│   │   │   ├── SettingsTabView+General.swift
│   │   │   ├── SettingsTabView+VibesAI.swift
│   │   │   ├── SettingsTabView.swift
│   │   │   └── SettingsValueRow.swift
│   │   ├── StyleTabView+KeyVoxVibes.swift
│   │   ├── StyleTabView.swift
│   │   ├── ThirdPartyNoticesView.swift
│   │   ├── Clips/
│   │   │   ├── ClipColorAppearance.swift
│   │   │   ├── ClipColorPicker.swift
│   │   │   ├── ClipDeleteConfirmation.swift
│   │   │   ├── ClipEditorItem.swift
│   │   │   ├── ClipEditorView.swift
│   │   │   ├── ClipLookPickers.swift
│   │   │   ├── ClipPickerSelectionStyle.swift
│   │   │   ├── ClipShapeIcon.swift
│   │   │   ├── ClipShapePicker.swift
│   │   │   ├── ClipsCopy.swift
│   │   │   ├── ClipsDrawer.swift
│   │   │   ├── ClipsDrawerRow.swift
│   │   │   ├── ClipsDrawerStarredList.swift
│   │   │   └── ClipsDrawerSwipeToDelete.swift
│   │   ├── Components/
│   │   │   ├── App/
│   │   │   │   ├── AppActionButton.swift
│   │   │   │   ├── AppCard.swift
│   │   │   │   ├── AppHighlightGlow.swift
│   │   │   │   ├── AppIconTile.swift
│   │   │   │   ├── AppPageIndicator.swift
│   │   │   │   ├── AppReadableWidth.swift
│   │   │   │   ├── AppRoundIconButton.swift
│   │   │   │   ├── AppScrollEdgeFade.swift
│   │   │   │   ├── AppScrollMetrics.swift
│   │   │   │   ├── AppScrollScreen.swift
│   │   │   │   ├── AppSheetBottomPadding.swift
│   │   │   │   ├── AppTheme.swift
│   │   │   │   ├── AppTintedScrollIndicator.swift
│   │   │   │   ├── AppTintedScrollView.swift
│   │   │   │   ├── AppToolbarContent.swift
│   │   │   │   ├── AppTranscriptBox.swift
│   │   │   │   ├── AppTranscriptSurface.swift
│   │   │   │   ├── ScrollBottomHold.swift
│   │   │   │   ├── SetupVideoCaptionView.swift
│   │   │   │   └── ViewDidAppearObserver.swift
│   │   │   ├── AppUpdatePrompt.swift
│   │   │   ├── AutoFocusTextField.swift
│   │   │   ├── DeletionConfirmation.swift
│   │   │   ├── DeletionConfirmationItem.swift
│   │   │   ├── DownloadConfirmation.swift
│   │   │   ├── HuggingWidthLayout.swift
│   │   │   ├── InlineWarningRow.swift
│   │   │   ├── LogoBarView.swift
│   │   │   ├── LoopingVideoPlayer.swift
│   │   │   ├── ModelDownloaderCardView.swift
│   │   │   ├── ModelDownloadProgress.swift
│   │   │   ├── ModelUpdatePrompt.swift
│   │   │   ├── NativeActivityIndicator.swift
│   │   │   ├── PlaybackVoicePickerMenu.swift
│   │   │   ├── ShareSheetPresenter.swift
│   │   │   └── SpeakMark/
│   │   │       ├── SpeakMarkBodyShape.swift
│   │   │       ├── SpeakMarkGeometry.swift
│   │   │       ├── SpeakMarkView.swift
│   │   │       ├── SpeakMarkVoiceView.swift
│   │   │       └── SpeakMarkWaveShape.swift
│   │   ├── DictionaryTabView/
│   │   │   ├── DictionaryEntryRowView.swift
│   │   │   ├── DictionaryFloatingAddButton.swift
│   │   │   ├── DictionarySortMode.swift
│   │   │   ├── DictionaryTabView.swift
│   │   │   ├── DictionaryWordEditorMode.swift
│   │   │   └── DictionaryWordEditorView.swift
│   │   ├── DictationShortcutSetup/
│   │   │   ├── DictationShortcutSetupBrowsingView.swift
│   │   │   ├── DictationShortcutSetupOnboardingView.swift
│   │   │   ├── DictationShortcutSetupPage.swift
│   │   │   ├── DictationShortcutSetupPageView.swift
│   │   │   ├── DictationShortcutSetupVideoAsset.swift
│   │   │   ├── DictationShortcutSetupVideoView.swift
│   │   │   ├── ShortcutIntroPurpose.swift
│   │   │   ├── ShortcutIntroView.swift
│   │   │   ├── ShortcutSetupNavigationBar.swift
│   │   │   ├── ShortcutSetupPagerView.swift
│   │   │   ├── ShortcutSetupPagingView.swift
│   │   │   └── ShortcutSetupVideoPageView.swift
│   │   ├── HomeTabView/
│   │   │   ├── HomeTabView.swift
│   │   │   ├── IOSPromotionCard.swift
│   │   │   ├── IOSPromotionCarousel.swift
│   │   │   ├── IOSPromotionCloseAnimation.swift
│   │   │   ├── LastTranscriptionCardView.swift
│   │   │   └── TTS/
│   │   │       ├── HomeTabView+TTS.swift
│   │   │       ├── HomeTabView+TTSPresentation.swift
│   │   │       ├── HomeTabView+TTSReader.swift
│   │   │       ├── HomeTabView+TTSShare.swift
│   │   │       ├── HomeTabView+TTSTranscript.swift
│   │   │       ├── HomeTabView+TTSTransport.swift
│   │   │       ├── TTSCardHeaderLayout.swift
│   │   │       ├── TTSLiveProgressScrubber.swift
│   │   │       ├── TTSPlaybackRow.swift
│   │   │       ├── TTSPlaybackScrubber.swift
│   │   │       ├── TTSPlaybackTimeLabels.swift
│   │   │       ├── TTSReplayProgressScrubber.swift
│   │   │       ├── TTSScrubSettling.swift
│   │   │       ├── TTSScrubberTrack.swift
│   │   │       ├── TTSShareAudioButton.swift
│   │   │       └── TTSTransportButton.swift
│   │   ├── KeyVoxSpeak/
│   │   │   ├── KeyVoxSpeakFasterSceneView.swift
│   │   │   ├── KeyVoxSpeakIntroSheetView.swift
│   │   │   ├── KeyVoxSpeakInstallCardView.swift
│   │   │   ├── KeyVoxSpeakPageTitleTextSize.swift
│   │   │   ├── KeyVoxSpeakPasteSceneView.swift
│   │   │   ├── KeyVoxSpeakSceneAView.swift
│   │   │   ├── KeyVoxSpeakSceneBView.swift
│   │   │   ├── KeyVoxSpeakSceneCView.swift
│   │   │   ├── KeyVoxSpeakSheetView.swift
│   │   │   ├── KeyVoxSpeakSheetView+SpeakAnywhere.swift
│   │   │   ├── KeyVoxSpeakUnlockScene.swift
│   │   │   └── TTSUnlockSheetView.swift
│   │   ├── KeyVoxVibes/
│   │   │   ├── KeyVoxVibesIntroSheetView.swift
│   │   │   ├── KeyVoxVibesPageTitleTextSize.swift
│   │   │   ├── KeyVoxVibesSceneAView.swift
│   │   │   ├── KeyVoxVibesSceneBView.swift
│   │   │   ├── KeyVoxVibesSceneCView.swift
│   │   │   ├── KeyVoxVibesSheetView.swift
│   │   │   ├── KeyVoxVibesUnlockScene.swift
│   │   │   └── KeyVoxVibesUnlockSheetView.swift
│   │   ├── KeyboardToolbar/
│   │   │   ├── KeyboardPhoneAppearanceReader.swift
│   │   │   ├── KeyboardToolbarAddButtonCard.swift
│   │   │   ├── KeyboardToolbarButtonEffects.swift
│   │   │   ├── KeyboardToolbarCard.swift
│   │   │   ├── KeyboardToolbarCopy.swift
│   │   │   ├── KeyboardToolbarDragGesture.swift
│   │   │   ├── KeyboardToolbarEmptySpace.swift
│   │   │   ├── KeyboardToolbarGalleryChips.swift
│   │   │   ├── KeyboardToolbarGalleryDetails.swift
│   │   │   ├── KeyboardToolbarGalleryGrid.swift
│   │   │   ├── KeyboardToolbarGalleryRows.swift
│   │   │   ├── KeyboardToolbarGallerySearchField.swift
│   │   │   ├── KeyboardToolbarGallerySheet.swift
│   │   │   ├── KeyboardToolbarGalleryTile.swift
│   │   │   ├── KeyboardToolbarGalleryTileName.swift
│   │   │   ├── KeyboardToolbarKeyFace.swift
│   │   │   ├── KeyboardToolbarLetterRow.swift
│   │   │   ├── KeyboardToolbarLook.swift
│   │   │   ├── KeyboardToolbarMagnifiedKey.swift
│   │   │   ├── KeyboardToolbarMicrophoneFace.swift
│   │   │   ├── KeyboardToolbarMicrophoneStyleRow.swift
│   │   │   ├── KeyboardToolbarMiniature.swift
│   │   │   ├── KeyboardToolbarMotion.swift
│   │   │   ├── KeyboardToolbarMoveRow.swift
│   │   │   ├── KeyboardToolbarNewBadge.swift
│   │   │   ├── KeyboardToolbarPanel.swift
│   │   │   ├── KeyboardToolbarPicture.swift
│   │   │   ├── KeyboardToolbarPlacement.swift
│   │   │   ├── KeyboardToolbarPreview.swift
│   │   │   ├── KeyboardToolbarPreviewRow.swift
│   │   │   ├── KeyboardToolbarRemoveButton.swift
│   │   │   ├── KeyboardToolbarRestingGuide.swift
│   │   │   ├── KeyboardToolbarRowGeometry.swift
│   │   │   ├── KeyboardToolbarResetConfirmation.swift
│   │   │   └── KeyboardToolbarScreen.swift
│   │   ├── LanguageList/
│   │   │   ├── LanguageListOption.swift
│   │   │   ├── LanguageListRow.swift
│   │   │   ├── LanguageListScreen.swift
│   │   │   ├── LanguageListSearchField.swift
│   │   │   └── LanguageListSelectedCard.swift
│   │   ├── Onboarding/
│   │   │   ├── OnboardingEnableKeyboardScreen.swift
│   │   │   ├── OnboardingFlowView.swift
│   │   │   ├── OnboardingKeyboardLanguagesScreen.swift
│   │   │   ├── OnboardingLanguageScreen.swift
│   │   │   ├── OnboardingLogoPopInSequence.swift
│   │   │   ├── OnboardingNavigationStack.swift
│   │   │   ├── OnboardingSetupScreen.swift
│   │   │   ├── OnboardingStepRow.swift
│   │   │   ├── OnboardingWelcomeScreen.swift
│   │   │   └── Tour/
│   │   │       ├── OnboardingKeyboardTourGuidanceText.swift
│   │   │       ├── OnboardingKeyboardTourSceneAView.swift
│   │   │       ├── OnboardingKeyboardTourSceneBView.swift
│   │   │       ├── OnboardingKeyboardTourSceneCView.swift
│   │   │       └── OnboardingKeyboardTourScreen.swift
│   │   ├── Page/
│   │   │   ├── PageCopy.swift
│   │   │   ├── PageDrawerPlacement.swift
│   │   │   ├── PageFont+AppFont.swift
│   │   │   ├── PageLayout.swift
│   │   │   ├── PageLineSpacing.swift
│   │   │   ├── PageLineSpacingIcon.swift
│   │   │   ├── PageLookOptionRow.swift
│   │   │   ├── PageLookPanel.swift
│   │   │   ├── PageLookPanelBackgroundView.swift
│   │   │   ├── PageLookPanelEdge.swift
│   │   │   ├── PageLookPanelHostingController.swift
│   │   │   ├── PageLookPanelPlacement.swift
│   │   │   ├── PageLookPanelTransition.swift
│   │   │   ├── PageLookTile.swift
│   │   │   ├── PagePanelOverlayView.swift
│   │   │   ├── PagePanelPresentationController.swift
│   │   │   ├── PagePanelPresenter.swift
│   │   │   ├── PageTextCount.swift
│   │   │   ├── PageTextEditor.swift
│   │   │   ├── PageTextSize.swift
│   │   │   ├── PageTextSizeRow.swift
│   │   │   ├── PageTheme.swift
│   │   │   ├── PageThemeRow.swift
│   │   │   ├── PageToolbar.swift
│   │   │   ├── PageToolbarBarItem.swift
│   │   │   ├── PageToolbarButton.swift
│   │   │   ├── PageToolbarIconTint.swift
│   │   │   ├── PageToolbarIconTintMarker.swift
│   │   │   └── PageToolbarLeadingContent.swift
│   │   ├── SpeakAnywhereSetup/
│   │   │   ├── SpeakAnywhereSetupBrowsingView.swift
│   │   │   ├── SpeakAnywhereSetupCopy.swift
│   │   │   ├── SpeakAnywhereSetupErrorAlert.swift
│   │   │   ├── SpeakAnywhereSetupPage.swift
│   │   │   ├── SpeakAnywhereSetupPageView.swift
│   │   │   ├── SpeakAnywhereSetupPresenceModifier.swift
│   │   │   └── SpeakAnywhereTryItView.swift
│   │   ├── Scratch/
│   │   │   ├── ScratchClearConfirmation.swift
│   │   │   ├── ScratchCopy.swift
│   │   │   ├── ScratchCountStrip.swift
│   │   │   ├── ScratchHomeButton.swift
│   │   │   ├── ScratchPage.swift
│   │   │   └── ScratchView.swift
│   │   ├── SpeakReader/
│   │   │   ├── SpeakReaderCopy.swift
│   │   │   ├── SpeakReaderCopyButton.swift
│   │   │   ├── SpeakReaderDock.swift
│   │   │   ├── SpeakReaderDockButton.swift
│   │   │   ├── SpeakReaderDockVisibility.swift
│   │   │   ├── SpeakReaderPage.swift
│   │   │   └── SpeakReaderView.swift
│   │   └── SpeakVoices/
│   │       ├── SpeakInstallProgressText.swift
│   │       ├── SpeakVoiceDownloadRing.swift
│   │       ├── SpeakVoicePreviewButton.swift
│   │       ├── SpeakVoicesAddSection.swift
│   │       ├── SpeakVoicesCopy.swift
│   │       ├── SpeakVoicesDeletionConfirmation.swift
│   │       ├── SpeakVoicesEngineCard.swift
│   │       ├── SpeakVoicesInstalledSection.swift
│   │       ├── SpeakVoicesScreen.swift
│   │       └── SpeakVoicesSectionHeading.swift
├── KeyVox Transcription AU/
│   ├── App/
│   │   ├── TranscriptionAU.swift
│   │   ├── TranscriptionAUServiceRegistry.swift
│   │   └── TranscriptionAUViewController.swift
│   ├── Core/
│   │   ├── TranscriptionAUMessageChannel.swift
│   │   ├── TranscriptionAURestyle.swift
│   │   ├── TranscriptionAUSelectedVibe.swift
│   │   └── TranscriptionAUSession.swift
│   ├── Info.plist
│   ├── KeyVoxTranscriptionAU.entitlements
│   └── PrivacyInfo.xcprivacy
├── KeyVox Speak AU/
│   ├── App/
│   │   ├── SpeakAU.swift
│   │   └── SpeakAUViewController.swift
│   ├── Core/
│   │   ├── SpeakAUMessageChannel.swift
│   │   └── SpeakAUSynthesisService.swift
│   ├── Info.plist
│   ├── KeyVoxSpeakAU.entitlements
│   └── PrivacyInfo.xcprivacy
├── KeyVox Keyboard/
│   ├── App/
│   │   ├── KeyboardContainingAppLauncher.swift
│   │   ├── KeyboardViewController+Clips.swift
│   │   ├── KeyboardViewController+Debug.swift
│   │   ├── KeyboardViewController+Emoji.swift
│   │   ├── KeyboardViewController+EmojiSearch.swift
│   │   ├── KeyboardViewController+PresentationLifecycle.swift
│   │   ├── KeyboardViewController+RescuedDictation.swift
│   │   ├── KeyboardViewController+Split.swift
│   │   ├── KeyboardViewController+Swipe.swift
│   │   ├── KeyboardViewController+Typing.swift
│   │   ├── KeyboardViewController+TypingLanguage.swift
│   │   └── KeyboardViewController.swift
│   ├── Core/
│   │   ├── Clips/
│   │   │   ├── KeyboardClipsDrawerLayout.swift
│   │   │   └── KeyboardStarredClipsStore.swift
│   │   ├── Dictation/
│   │   │   ├── AudioIndicatorDriver.swift
│   │   │   ├── DictationChange/
│   │   │   │   ├── KeyboardDictationChangeArtifactStore.swift
│   │   │   │   ├── KeyboardDictationChangeController+Actions.swift
│   │   │   │   ├── KeyboardDictationChangeController+Session.swift
│   │   │   │   ├── KeyboardDictationChangeController+Variants.swift
│   │   │   │   ├── KeyboardDictationChangeController.swift
│   │   │   │   └── KeyboardDictationChangeSession.swift
│   │   │   ├── KeyboardLocalStyleRewriteTextTransformer.swift
│   │   │   ├── KeyboardDictationController.swift
│   │   │   ├── KeyboardRescuedDictationStore.swift
│   │   │   └── Standalone/
│   │   │       ├── KeyboardTranscriptionAUClient.swift
│   │   │       ├── KeyboardMicrophoneCapture.swift
│   │   │       ├── KeyboardMicrophoneCaptureSchemeHandler.swift
│   │   │       ├── KeyboardMicrophoneSelection.swift
│   │   │       ├── KeyboardStandaloneDictating.swift
│   │   │       ├── KeyboardStandaloneDictation.swift
│   │   │       └── MicrophoneCapture.html
│   │   ├── Emoji/
│   │   │   ├── KeyboardEmojiCategoryMemory.swift
│   │   │   ├── KeyboardEmojiContrastCheck.swift
│   │   │   ├── KeyboardEmojiFrequentlyUsedStore.swift
│   │   │   ├── KeyboardEmojiGlyphRenderer.swift
│   │   │   ├── KeyboardEmojiGridGeometry.swift
│   │   │   ├── KeyboardEmojiPanel.swift
│   │   │   ├── KeyboardEmojiPredictionsIndex.swift
│   │   │   ├── KeyboardEmojiSearchGeometry.swift
│   │   │   ├── KeyboardEmojiSearchIndex.swift
│   │   │   ├── KeyboardEmojiSearchSkinTonePickerLayout.swift
│   │   │   ├── KeyboardEmojiSections.swift
│   │   │   ├── KeyboardEmojiSilhouetteRenderer.swift
│   │   │   ├── KeyboardEmojiSkinTonePickerLayout.swift
│   │   │   ├── KeyboardEmojiSkinToneStore.swift
│   │   │   ├── KeyboardEmojiSupport.swift
│   │   │   └── KeyboardEmojiTwoPersonPickerLayout.swift
│   │   ├── Feedback/
│   │   │   ├── KeyboardHapticsSettingsStore.swift
│   │   │   ├── KeyboardInteractionHaptics.swift
│   │   │   ├── KeyboardKeypressHaptics.swift
│   │   │   ├── KeyboardTextInputHapticPattern.swift
│   │   │   └── KeyboardTextInputHapticPlayer.swift
│   │   ├── Input/
│   │   │   ├── KeyboardCompactKeysHoldController.swift
│   │   │   ├── KeyboardCursorTrackpadSupport.swift
│   │   │   ├── KeyboardDeleteRepeatSchedule.swift
│   │   │   ├── KeyboardDocumentIdentifier.swift
│   │   │   ├── KeyboardHeldKeyController.swift
│   │   │   ├── KeyboardKeyActivation.swift
│   │   │   ├── KeyboardLetterCaseController.swift
│   │   │   ├── KeyboardSmartDeletion.swift
│   │   │   ├── KeyboardSpaceLanguageSlide.swift
│   │   │   ├── KeyboardSpecialKeyInteractionSupport.swift
│   │   │   ├── KeyboardSplitGesture.swift
│   │   │   ├── KeyboardSplitGestureDetector.swift
│   │   │   ├── KeyboardSymbolPageReturnTracker.swift
│   │   │   ├── KeyboardTextInputController.swift
│   │   │   ├── KeyboardTouchRouterGestureRecognizer.swift
│   │   │   ├── KeyboardWordDeletion.swift
│   │   │   ├── smart_delete_after_word_characters.txt
│   │   │   └── smart_delete_before_word_characters.txt
│   │   ├── Prediction/
│   │   │   ├── KeyboardEverydayKnownNames.swift
│   │   │   ├── KeyboardPersonalVocabularyBuilder.swift
│   │   │   ├── KeyboardPredictionCoordinator.swift
│   │   │   ├── KeyboardPredictionEngine.swift
│   │   │   ├── KeyboardSwipePlace.swift
│   │   │   ├── KeyboardTypingLanguage.swift
│   │   │   ├── KeyboardTypingMemory.swift
│   │   │   └── KeyboardTypingTraits.swift
│   │   ├── Settings/
│   │   │   └── KeyboardAppSettingsStore.swift
│   │   ├── Split/
│   │   │   ├── KeyboardKeyRowSpans.swift
│   │   │   ├── KeyboardSplitBottomRowGeometry.swift
│   │   │   ├── KeyboardSplitGeometry.swift
│   │   │   ├── KeyboardSplitRowLayout.swift
│   │   │   ├── KeyboardSplitRowPlan.swift
│   │   │   └── KeyboardSplitState.swift
│   │   ├── Text/
│   │   │   ├── KeyboardCapsLockStateStore.swift
│   │   │   ├── KeyboardDictionaryCasingStore.swift
│   │   │   ├── KeyboardInsertionCapitalizationCoordinator.swift
│   │   │   └── KeyboardInsertionSpacingCoordinator.swift
│   │   ├── Theme/
│   │   │   ├── KeyboardThemeColor+UIKit.swift
│   │   │   └── KeyboardThemeTrait.swift
│   │   ├── Transport/
│   │   │   ├── KeyboardIPCManager.swift
│   │   │   ├── KeyboardTransportDisplayState.swift
│   │   │   ├── KeyboardTTSController.swift
│   │   │   └── KeyVoxIPCLiveMeterSignalState+AudioIndicator.swift
│   │   ├── KeyboardKeyFlipWave.swift
│   │   ├── KeyboardLayoutGeometry.swift
│   │   ├── KeyboardLetterRows.swift
│   │   ├── KeyboardKeysMode.swift
│   │   ├── KeyboardDisplay.swift
│   │   ├── KeyboardDisplayZoom.swift
│   │   ├── KeyboardFieldBottomRowKeys.swift
│   │   ├── KeyboardFieldKeys.swift
│   │   ├── KeyboardWebEndings.swift
│   │   ├── KeyboardFoldableDisplay.swift
│   │   ├── KeyboardScreenShape.swift
│   │   ├── KeyboardDictationModelStatus.swift
│   │   ├── KeyboardInstalledModels.swift
│   │   ├── KeyboardModelAvailability.swift
│   │   ├── KeyboardNumberPadGeometry.swift
│   │   ├── KeyboardNumberPadLayout.swift
│   │   ├── KeyboardOpeningLayout.swift
│   │   ├── KeyboardReturnKeyStyle.swift
│   │   ├── KeyboardState.swift
│   │   ├── KeyboardStyle.swift
│   │   ├── KeyboardSuggestionTitlePlacement.swift
│   │   ├── KeyboardSymbolLayout.swift
│   │   ├── KeyboardTopRowAccessoryLayout.swift
│   │   ├── KeyboardToolbarMode.swift
│   │   ├── KeyboardToolbarSlotPlan.swift
│   │   └── KeyboardTypography.swift
│   ├── Info.plist
│   ├── InfoPlist.xcstrings
│   ├── KeyVoxKeyboard.entitlements
│   ├── Localizable.xcstrings
│   ├── PrivacyInfo.xcprivacy
│   └── Views/
│       ├── FullAccessView.swift
│       ├── KeyboardInputHostView.swift
│       ├── KeyboardRootView.swift
│       ├── KeyboardRootView+ClipsDrawer.swift
│       ├── Clips/
│       │   ├── KeyboardClipsCopy.swift
│       │   ├── KeyboardClipsDrawerAutoscroll.swift
│       │   ├── KeyboardClipsDrawerTileView.swift
│       │   ├── KeyboardClipsDrawerView+Grow.swift
│       │   ├── KeyboardClipsDrawerView+Reorder.swift
│       │   ├── KeyboardClipsDrawerView.swift
│       │   └── KeyboardDrawerWaveReveal.swift
│       ├── Components/
│       │   ├── KeyboardCancelButton.swift
│       │   ├── KeyboardCapsLockButton.swift
│       │   ├── KeyboardHeldKeyPopupView.swift
│       │   ├── KeyboardHitTargetButton.swift
│       │   ├── KeyboardKeyFlipTransition.swift
│       │   ├── KeyboardKeyGridPage.swift
│       │   ├── KeyboardKeyGridView+DrawerFlip.swift
│       │   ├── KeyboardKeyGridView+Split.swift
│       │   ├── KeyboardKeyGridView+SplitFlip.swift
│       │   ├── KeyboardKeyGridView+Swipe.swift
│       │   ├── KeyboardKeyGridView+Touches.swift
│       │   ├── KeyboardKeyGridView.swift
│       │   ├── KeyboardKeyPopupView.swift
│       │   ├── KeyboardKeyTouchSession.swift
│       │   ├── KeyboardKeyView.swift
│       │   ├── KeyboardLanguageCodeLabel.swift
│       │   ├── KeyboardLogoBarView.swift
│       │   ├── KeyboardRoundedBorderRenderer.swift
│       │   ├── KeyboardSettingsToggleButton.swift
│       │   ├── KeyboardSpeakButton.swift
│       │   ├── KeyboardSwipeTrailView.swift
│       │   ├── KeyboardSuggestionBarView.swift
│       │   ├── KeyboardSuggestionWordButton.swift
│       │   └── KeyboardVibesButton.swift
│       └── Emoji/
│           ├── KeyboardEmojiCategoryBar+Scrub.swift
│           ├── KeyboardEmojiCategoryBar.swift
│           ├── KeyboardEmojiCategoryStyle.swift
│           ├── KeyboardEmojiCell.swift
│           ├── KeyboardEmojiChoiceHighlightView.swift
│           ├── KeyboardEmojiGlyphView.swift
│           ├── KeyboardEmojiGridLayout.swift
│           ├── KeyboardEmojiPageView+SkinTones.swift
│           ├── KeyboardEmojiPageView.swift
│           ├── KeyboardEmojiPickerPanelShape.swift
│           ├── KeyboardEmojiSearchFieldView.swift
│           ├── KeyboardEmojiSearchResultsView+SkinTones.swift
│           ├── KeyboardEmojiSearchResultsView.swift
│           ├── KeyboardEmojiSkinTonePickerView.swift
│           └── KeyboardEmojiTwoPersonPickerView.swift
├── KeyVox Share/
│   ├── Base.lproj/
│   │   └── MainInterface.storyboard
│   ├── ContentExtractor/
│   │   ├── KeyVoxShareContentExtractor.swift
│   │   ├── KeyVoxShareContentExtractorDiagnostics.swift
│   │   ├── KeyVoxShareImageItemLoader.swift
│   │   ├── KeyVoxShareItemProviderLoader.swift
│   │   ├── KeyVoxShareOCRPipeline.swift
│   │   ├── KeyVoxShareOCRRenderingPolicy.swift
│   │   ├── KeyVoxSharePDFExtractor.swift
│   │   ├── KeyVoxShareTextSupport.swift
│   │   └── KeyVoxShareWebExtractor.swift
│   ├── Views/
│   │   └── ShareFeedbackView.swift
│   ├── Info.plist
│   ├── KeyVoxShare.entitlements
│   ├── KeyVoxShareAppLauncher.swift
│   ├── KeyVoxShareBridge.swift
│   ├── Localizable.xcstrings
│   ├── PrivacyInfo.xcprivacy
│   └── ShareViewController.swift
├── KeyVox Widget/
│   ├── AppIntent.swift
│   ├── Assets.xcassets/
│   ├── Info.plist
│   ├── KeyVox Widget.entitlements
│   ├── KeyVox_WidgetBundle.swift
│   ├── KeyVox_WidgetLiveActivity.swift
│   ├── Localizable.xcstrings
│   └── PrivacyInfo.xcprivacy
├── KeyVoxiOSTests/
│   ├── App/
│   │   ├── AppActionButtonPresenceTests.swift
│   │   ├── AppUpdatePolicyEvaluatorTests.swift
│   │   ├── AppHapticsDecisionTests.swift
│   │   ├── AppSettingsStoreTests.swift
│   │   ├── ClipStoreTests.swift
│   │   ├── ClipsKeyboardHandoffTests.swift
│   │   ├── CloudSyncCoordinatorTests.swift
│   │   ├── DictationShortcutSetupIntroControllerTests.swift
│   │   ├── Integration/
│   │   │   └── SpeakAUFrameCodingTests.swift
│   │   ├── KeyboardLanguages/
│   │   │   ├── KeyboardLetterLayoutNameTests.swift
│   │   │   └── KeyboardTypingLanguageSelectionTests.swift
│   │   ├── KeyboardToolbar/
│   │   │   ├── AppSettingsStoreKeyboardToolbarTests.swift
│   │   │   ├── KeyboardToolbarGallerySearchTests.swift
│   │   │   ├── KeyboardToolbarLayoutStorageTests.swift
│   │   │   ├── KeyboardToolbarLayoutTests.swift
│   │   │   └── KeyboardToolbarNewButtonsTests.swift
│   │   ├── KeyVoxSessionLiveActivityCoordinatorTests.swift
│   │   ├── KeyVoxSpeakIntroControllerTests.swift
│   │   ├── KeyVoxURLRouterTests.swift
│   │   ├── KeyVoxURLRouteTests.swift
│   │   ├── KeyVoxVibesAccessMatrixTests.swift
│   │   ├── KeyVoxVibesIntroControllerTests.swift
│   │   ├── KeyVoxVibesPurchaseControllerTests.swift
│   │   ├── ModelManagerTests.swift
│   │   ├── OnboardingKeyboardAccessProbeTests.swift
│   │   ├── OnboardingKeyboardTourStateTests.swift
│   │   ├── OnboardingMicrophonePermissionControllerTests.swift
│   │   ├── OnboardingDownloadNetworkMonitorTests.swift
│   │   ├── OnboardingSetupStateTests.swift
│   │   ├── OnboardingStoreTests.swift
│   │   ├── PageTextCountTests.swift
│   │   ├── ScratchStoreTests.swift
│   │   ├── ScratchURLRouteTests.swift
│   │   ├── SharedPathsTests.swift
│   │   ├── ShortcutDictationCoordinatorTests.swift
│   │   ├── ShortcutSpeakCoordinatorTests.swift
│   │   ├── SpeakAnywhereSetupControllerTests.swift
│   │   ├── SpeakAnywhereSetupPresenceTests.swift
│   │   ├── SpeakClipboardReaderTests.swift
│   │   ├── StyleRewriteLatestArtifactStoreTests.swift
│   │   ├── TTSPurchaseControllerTests.swift
│   │   ├── WeeklyWordStatsCloudSyncTests.swift
│   │   └── WeeklyWordStatsStoreTests.swift
│   ├── Core/
│   │   ├── Audio/
│   │   │   ├── AudioBluetoothRoutePolicyTests.swift
│   │   │   ├── AudioInputPreferenceResolverTests.swift
│   │   │   └── StoppedCaptureProcessorTests.swift
│   │   ├── Keyboard/
│   │   │   ├── KeyboardClipsDrawerLayoutTests.swift
│   │   │   ├── KeyboardCompactKeysTests.swift
│   │   │   ├── KeyboardCursorTrackpadSupportTests.swift
│   │   │   ├── KeyboardDeterministicDictationFormatterTests.swift
│   │   │   ├── KeyboardDictationChangeControllerTests.swift
│   │   │   ├── KeyboardDictationControllerTests.swift
│   │   │   ├── KeyboardDocumentIdentifierTests.swift
│   │   │   ├── KeyboardEmojiCategoryMemoryTests.swift
│   │   │   ├── KeyboardEmojiCategoryStyleTests.swift
│   │   │   ├── KeyboardEmojiGridGeometryTests.swift
│   │   │   ├── KeyboardEmojiSearchKeysTests.swift
│   │   │   ├── KeyboardEmojiSearchSkinTonePickerLayoutTests.swift
│   │   │   ├── KeyboardEmojiSkinTonePickerLayoutTests.swift
│   │   │   ├── KeyboardEmojiSupportTests.swift
│   │   │   ├── KeyboardFieldKeysTests.swift
│   │   │   ├── KeyboardInteractionHapticsTests.swift
│   │   │   ├── KeyboardKeyFlipWaveTests.swift
│   │   │   ├── KeyboardLetterCaseControllerTests.swift
│   │   │   ├── KeyboardLetterRowsTests.swift
│   │   │   ├── KeyboardMicrophoneSelectionTests.swift
│   │   │   ├── KeyboardPredictionCoordinatorTests.swift
│   │   │   ├── KeyboardRescuedDictationStoreTests.swift
│   │   │   ├── KeyboardSpaceLanguageSlideTests.swift
│   │   │   ├── KeyboardSplitGeometryTests.swift
│   │   │   ├── KeyboardSplitGestureDetectorTests.swift
│   │   │   ├── KeyboardSplitMeasuredFrames.swift
│   │   │   ├── KeyboardStarredClipsStoreTests.swift
│   │   │   ├── KeyboardSuggestionTitlePlacementTests.swift
│   │   │   ├── KeyboardSwipeSpacingTests.swift
│   │   │   ├── KeyboardSwipeTestKeyboard.swift
│   │   │   ├── KeyboardSwipeTestPath.swift
│   │   │   ├── KeyboardSwipedWordDeletionTests.swift
│   │   │   ├── KeyboardToolbarModeTests.swift
│   │   │   ├── KeyboardToolbarSlotPlanTests.swift
│   │   │   ├── KeyboardTextInputControllerTests.swift
│   │   │   ├── KeyboardTypingMemoryLanguageTests.swift
│   │   │   ├── KeyboardTypingMemoryResetTests.swift
│   │   │   ├── KeyboardViewControllerTests.swift
│   │   │   └── KeyboardWordDeletionTests.swift
│   │   ├── LocalRewriteModel/
│   │   │   └── LocalRewriteBackgroundDownloadJobTests.swift
│   │   ├── ModelDownloader/
│   │   │   ├── ModelBackgroundDownloadCoordinatorTests.swift
│   │   │   └── ModelBackgroundDownloadJobTests.swift
│   │   ├── TTS/
│   │   │   ├── SpeakAU/
│   │   │   │   ├── FallbackPocketTTSEngineRuntimeTests.swift
│   │   │   │   └── SpeakAUPocketTTSRuntimeTests.swift
│   │   │   ├── TTSManager/
│   │   │   │   ├── TTSManagerLifecycleTests.swift
│   │   │   │   └── TTSManagerPolicyTests.swift
│   │   │   ├── TTSPlaybackCoordinator/
│   │   │   │   ├── SimulatedSynthesisTimeline.swift
│   │   │   │   ├── TTSComputeRunwayPolicyTests.swift
│   │   │   │   ├── TTSPlaybackCoordinatorAudioSessionTests.swift
│   │   │   │   ├── TTSPlaybackCoordinatorComputeRunwayTests.swift
│   │   │   │   ├── TTSPlaybackCoordinatorFadeOutTests.swift
│   │   │   │   ├── TTSPlaybackCoordinatorLiveSeekTests.swift
│   │   │   │   ├── TTSPlaybackLoudnessTests.swift
│   │   │   │   ├── TTSSeekHandoverTests.swift
│   │   │   │   └── TTSSeekTransitionTests.swift
│   │   │   ├── PocketTTSEngineTests.swift
│   │   │   ├── TTSPlaybackCoordinatorBufferingPolicyTests.swift
│   │   │   ├── TTSShareableAudioFileTests.swift
│   │   │   └── TTSSystemPlaybackTests.swift
│   │   └── Transcription/
│   │       └── TranscriptionManagerTests.swift
│   ├── Views/
│   │   ├── DictationShortcutSetupPageTests.swift
│   │   ├── InlineWarningRulesTests.swift
│   │   ├── KeyVoxSpeakFlowRulesTests.swift
│   │   ├── SpeakAnywhereSetupFlowRulesTests.swift
│   │   └── TTSPreparationPresentationPolicyTests.swift
│   └── KeyVoxiOSTests.swift
├── Shortcuts/
│   ├── Speak Anywhere.wflow
│   └── Toggle KeyVox Dictation.wflow
├── Launch Screen.storyboard
└── LaunchLogo.png

Packages/
├── KeyVoxCore/
│   ├── Sources/KeyVoxCore/
│   └── Tests/KeyVoxCoreTests/
├── KeyVoxTextComposition/
│   ├── Package.swift
│   ├── Sources/KeyVoxTextComposition/
│   └── Tests/KeyVoxTextCompositionTests/
├── KeyVoxPredictiveKeyboard/
│   ├── Package.swift
│   ├── Sources/
│   │   ├── KeyVoxPredictiveKeyboard/
│   │   │   ├── AccentKey.swift
│   │   │   ├── AccentSuggestionOverlay.swift
│   │   │   ├── CharacterList.swift
│   │   │   ├── ContestedTap.swift
│   │   │   ├── ContestedTapPolicy.swift
│   │   │   ├── ContextLanguageScorer.swift
│   │   │   ├── CorrectionRejections.swift
│   │   │   ├── EverydayKnownNames.swift
│   │   │   ├── FollowerTable.swift
│   │   │   ├── GrammarWords.swift
│   │   │   ├── HeldKeyCharacters.swift
│   │   │   ├── HeldKeyPopupLayout.swift
│   │   │   ├── KeyCenterMap.swift
│   │   │   ├── KeyVoxPredictiveKeyboardResources.swift
│   │   │   ├── KeyVoxTypingLanguageCatalog+Exported.swift
│   │   │   ├── LearnedCapitals.swift
│   │   │   ├── LearnedVocabulary.swift
│   │   │   ├── LearnedWords.swift
│   │   │   ├── LetterKeyLayout.swift
│   │   │   ├── MissingApostrophe.swift
│   │   │   ├── MissingSpaceCorrector.swift
│   │   │   ├── NeighborKeySlips.swift
│   │   │   ├── NoisyChannelCorrector.swift
│   │   │   ├── PersonalVocabulary.swift
│   │   │   ├── PersonalWordForms.swift
│   │   │   ├── PickVariety.swift
│   │   │   ├── PredictionComputer.swift
│   │   │   ├── PredictionComputer+AccentKey.swift
│   │   │   ├── PredictionModels.swift
│   │   │   ├── PredictionRequest.swift
│   │   │   ├── PredictionResult.swift
│   │   │   ├── PredictiveData/
│   │   │   │   ├── de/
│   │   │   │   ├── en/
│   │   │   │   ├── es/
│   │   │   │   ├── es-419/
│   │   │   │   ├── fr/
│   │   │   │   ├── fr-CA/
│   │   │   │   ├── letter_layouts/
│   │   │   │   └── web_endings.json
│   │   │   ├── PredictiveEngine.swift
│   │   │   ├── PredictiveTypingSession.swift
│   │   │   ├── RepeatedPicks.swift
│   │   │   ├── RevisionRequest.swift
│   │   │   ├── ScoredWordLines.swift
│   │   │   ├── SentenceEnding.swift
│   │   │   ├── SentenceOpeners.swift
│   │   │   ├── SmartQuotes.swift
│   │   │   ├── SuggestionBar.swift
│   │   │   ├── SuggestionBarComposer.swift
│   │   │   ├── SuggestionCandidateRanker.swift
│   │   │   ├── Swipe/
│   │   │   ├── TextEdit.swift
│   │   │   ├── TouchAlignmentScorer.swift
│   │   │   ├── TypedWordTouches.swift
│   │   │   ├── TypingMemory.swift
│   │   │   ├── TypingMemoryFile.swift
│   │   │   ├── TypingSlip.swift
│   │   │   ├── TypingLanguage.swift
│   │   │   ├── TypingLanguageCatalog+Bundled.swift
│   │   │   ├── TypingLanguageDictionary.swift
│   │   │   ├── TypingLanguageManifest.swift
│   │   │   ├── TypingLanguageResources.swift
│   │   │   ├── TypingTextContext.swift
│   │   │   ├── TypingTextRules.swift
│   │   │   ├── UnknownWordFollowers.swift
│   │   │   ├── WebEndings.swift
│   │   │   ├── WordCasing.swift
│   │   │   └── WordFollowers.swift
│   │   ├── KeyVoxTypingLanguageCatalog/
│   │   │   ├── LetterKeyLayoutFile.swift
│   │   │   ├── LetterKeyRow.swift
│   │   │   ├── TypingLanguageCatalog.swift
│   │   │   └── TypingLanguageLetterLayouts.swift
│   │   ├── KeyVoxTypingSimulation/
│   │   │   ├── KeyboardLayoutModel.swift
│   │   │   ├── SessionTyper.swift
│   │   │   ├── TypingRegressionCase.swift
│   │   │   └── TypingRegressionFixture.swift
│   │   └── KeyVoxPredictiveNative/
│   │       ├── KeyVoxPredictiveDictionary.cpp
│   │       ├── KeyVoxPredictiveNative.cpp
│   │       ├── include/KeyVoxPredictiveNative.h
│   │       ├── jni.h
│   │       └── latinime/
│   └── Tests/KeyVoxPredictiveKeyboardTests/
├── KeyVoxEmoji/
│   ├── Package.swift
│   ├── Sources/KeyVoxEmoji/
│   │   ├── Emoji.swift
│   │   ├── EmojiCatalog.swift
│   │   ├── EmojiCatalog+KeyboardSections.swift
│   │   ├── EmojiData/
│   │   │   ├── de/
│   │   │   ├── emoji_catalog.txt
│   │   │   ├── emoji_starters.txt
│   │   │   ├── en/
│   │   │   │   ├── emoji_predictions.txt
│   │   │   │   └── emoji_search.txt
│   │   │   ├── es/
│   │   │   ├── es-419/
│   │   │   └── fr/
│   │   ├── EmojiDataError.swift
│   │   ├── EmojiDataLocator.swift
│   │   ├── EmojiFrequentlyUsed.swift
│   │   ├── EmojiKeyboardCategory.swift
│   │   ├── EmojiKeyboardSection.swift
│   │   ├── EmojiPredictions.swift
│   │   ├── EmojiSearch.swift
│   │   └── EmojiTwoPersonTones.swift
│   └── Tests/KeyVoxEmojiTests/
├── KeyVoxKeyboardThemes/
│   ├── Package.swift
│   ├── Sources/KeyVoxKeyboardThemes/
│   │   ├── KeyboardThemeCatalog.swift
│   │   ├── KeyboardThemeColor.swift
│   │   ├── KeyboardThemeColor+iOSKeyBorder.swift
│   │   ├── KeyboardThemeColor+iOSMicrophone.swift
│   │   ├── KeyboardThemeID.swift
│   │   ├── KeyboardThemeKeyOpacity.swift
│   │   ├── KeyboardThemePalette.swift
│   │   ├── KeyboardThemePalette+iOSClassic.swift
│   │   ├── KeyboardThemePalette+iOSKeyVox.swift
│   │   ├── KeyboardThemePlatform.swift
│   │   ├── KeyboardThemeRGBA.swift
│   │   ├── KeyboardThemeShade.swift
│   │   ├── KeyboardThemeSwipeTrail.swift
│   │   └── KeyboardThemeSystemColor.swift
│   └── Tests/KeyVoxKeyboardThemesTests/
├── KeyVoxLinguistics/
│   ├── Package.swift
│   ├── Sources/KeyVoxLinguistics/
│   │   ├── AppleLexicalRole.swift
│   │   ├── AppleLinguisticAnalyzer.swift
│   │   ├── AppleLinguisticCapabilities.swift
│   │   ├── CapitalizedSpellings.swift
│   │   ├── HealthRoutingLinguisticAnalyzer.swift
│   │   ├── LexicalRole.swift
│   │   ├── LinguisticAnalysis.swift
│   │   ├── LinguisticAnalysisHealth.swift
│   │   ├── LinguisticAnalyzerFactory.swift
│   │   ├── LinguisticAnalyzing.swift
│   │   ├── LinguisticFeatures.swift
│   │   ├── LinguisticToken.swift
│   │   ├── ModelLanguageIdentifier.swift
│   │   ├── PennContextualRoleResolver.swift
│   │   ├── PennLexicalRole.swift
│   │   ├── PerceptronFeatures.swift
│   │   ├── PerceptronLinguisticAnalyzer.swift
│   │   ├── PerceptronModel.swift
│   │   ├── PerceptronModelLoader.swift
│   │   ├── PlatformLinguisticAnalyzer.swift
│   │   ├── Resources/
│   │   ├── UnicodeLinguisticAnalyzer.swift
│   │   ├── UnicodeWordTokenizer.swift
│   │   ├── WordNetLexicalDatabase.swift
│   │   └── WordNetLexicalRoleResolver.swift
│   └── Tests/KeyVoxLinguisticsTests/
├── KeyVoxModels/
│   ├── Package.swift
│   ├── Sources/KeyVoxModels/
│   │   ├── ModelFileIntegrity.swift
│   │   ├── WhisperBaseModelArtifact.swift
│   │   └── WhisperEncoderArtifact.swift
│   └── Tests/KeyVoxModelsTests/
├── KeyVoxState/
│   ├── Package.swift
│   ├── Sources/KeyVoxState/
│   │   ├── StateChannel.swift
│   │   ├── StateUpdates.swift
│   │   └── StateValue.swift
│   └── Tests/KeyVoxStateTests/
├── KeyVoxPromotions/
│   ├── Package.swift
│   ├── Sources/KeyVoxPromotions/
│   │   ├── PromotionCampaign.swift
│   │   ├── PromotionCampaign+Copy.swift
│   │   ├── PromotionCampaignValidator.swift
│   │   ├── PromotionCenter*.swift
│   │   ├── PromotionContent.swift
│   │   ├── PromotionDefaults.swift
│   │   ├── PromotionEligibility.swift
│   │   ├── PromotionLocalizedCopy.swift
│   │   ├── PromotionLossyList.swift
│   │   ├── PromotionManifest*.swift
│   │   ├── PromotionPlatform.swift
│   │   ├── PromotionResources.swift
│   │   ├── PromotionSelection.swift
│   │   ├── PromotionStateStore.swift
│   │   ├── PromotionUsedCampaignOptions.swift
│   │   ├── PromotionVersion.swift
│   │   └── Resources/campaigns.json
│   └── Tests/KeyVoxPromotionsTests/
├── KeyVoxClips/
│   ├── Package.swift
│   ├── Sources/KeyVoxClips/
│   │   ├── Clip.swift
│   │   ├── ClipColor.swift
│   │   ├── ClipLook.swift
│   │   ├── ClipLookAssigner.swift
│   │   ├── ClipReorderLanding.swift
│   │   ├── ClipShape.swift
│   │   ├── StarredClipOrder.swift
│   │   ├── StarredClipSnapshotItem.swift
│   │   └── StarredClipsSnapshot.swift
│   └── Tests/KeyVoxClipsTests/
├── KeyVoxSync/
│   ├── Package.swift
│   ├── Sources/KeyVoxSync/
│   │   ├── Database/
│   │   │   ├── HistoryPurge.swift
│   │   │   ├── HistoryTokenFile.swift
│   │   │   ├── KeyVoxDatabase.swift
│   │   │   ├── KeyVoxStoreDescription.swift
│   │   │   └── PersistentHistoryMerger.swift
│   │   ├── ICloud/
│   │   │   ├── ICloudActivityLog.swift
│   │   │   ├── ICloudContainer.swift
│   │   │   ├── ICloudSchemaSetup.swift
│   │   │   ├── ICloudSync.swift
│   │   │   └── NetworkPathWatcher.swift
│   │   └── Layout/
│   │       ├── ClipRecord.swift
│   │       ├── KeyVoxData.xcdatamodeld/
│   │       ├── KeyVoxDataLayout.swift
│   │       ├── LayoutVersionedRecord.swift
│   │       └── ScratchRecord.swift
│   └── Tests/KeyVoxSyncTests/
├── KeyVoxVoiceActivity/
│   ├── Artifacts/
│   │   ├── README.md
│   │   ├── build-whisper-xcframework.sh
│   │   └── whisper.xcframework/
│   ├── Package.swift
│   ├── Sources/
│   │   ├── CWhisper/
│   │   ├── KeyVoxVoiceActivity/
│   │   │   ├── LiveVoiceActivityDetector.swift
│   │   │   ├── VoiceActivityAnalyzing.swift
│   │   │   ├── VoiceActivityConfiguration.swift
│   │   │   ├── VoiceActivityDetector.swift
│   │   │   ├── VoiceActivityModelResource.swift
│   │   │   ├── WhisperRuntimeLogFilter.swift
│   │   │   └── Resources/ggml-silero-v5.1.2.bin
│   │   └── KeyVoxSpeechRuntime/SpeechRuntime.swift
│   └── Tests/KeyVoxVoiceActivityTests/
├── KeyVoxWhisper/
│   ├── Package.swift
│   ├── Sources/KeyVoxWhisper/
│   │   ├── KeyVoxWhisperLocalization.swift
│   │   ├── Resources/Localizable.xcstrings
│   │   ├── Segment.swift
│   │   ├── Whisper.swift
│   │   ├── WhisperComputePolicy.swift
│   │   ├── WhisperEncoderConfiguration.swift
│   │   ├── WhisperError.swift
│   │   ├── WhisperLanguage.swift
│   │   ├── WhisperModelLanguage.swift
│   │   ├── WhisperParams.swift
│   │   └── WhisperParamsSnapshot.swift
│   └── Tests/KeyVoxWhisperTests/
├── KeyVoxParakeet/
│   ├── Package.swift
│   ├── Sources/KeyVoxParakeet/
│   └── Tests/KeyVoxParakeetTests/
├── KeyVoxVibesAdapters/
│   ├── Package.swift
│   ├── Sources/KeyVoxVibesAdapters/
│   │   ├── KeyVoxVibesAdapterCatalog.swift
│   │   └── Resources/Adapters/
│   │       ├── casual-alpha-9-lora.gguf
│   │       └── polished-alpha-028-lora.gguf
│   └── Tests/KeyVoxVibesAdaptersTests/
│       └── KeyVoxVibesAdapterCatalogTests.swift
├── KeyVoxStyleRewrite/
│   ├── Package.swift
│   ├── Sources/KeyVoxStyleRewrite/
│   │   ├── ChillHeuristicFormatter.swift
│   │   ├── DictationTextTransforming.swift
│   │   ├── OutputRepair/
│   │   │   ├── OutputRepair.swift
│   │   │   ├── Repairs/
│   │   │   └── Support/
│   │   ├── Resources/Localizable.xcstrings
│   │   ├── StyleRewriteDictationConfiguration.swift
│   │   ├── StyleRewriteInputVariantSelection.swift
│   │   ├── StyleRewritePromptLeakGuard.swift
│   │   ├── StyleRewriteTextTransformer.swift
│   │   └── TextTransformChunkPlanner.swift
│   └── Tests/KeyVoxStyleRewriteTests/
├── KeyVoxLocalInference/
│   ├── Package.swift
│   ├── Sources/KeyVoxLocalInference/
│   │   ├── LocalLanguageModel.swift
│   │   ├── LocalLanguageModelGPUOffloadMode+Logging.swift
│   │   ├── LocalInferenceCancellationToken.swift
│   │   ├── LlamaLoadedModel.swift
│   │   ├── LlamaLocalLanguageModel*.swift
│   │   └── ProcessInfo+XCTest.swift
│   └── Tests/KeyVoxLocalInferenceTests/
│       ├── LocalLanguageModelCasualPromptLiveTests.swift
│       ├── LocalLanguageModelLiveTestSupport.swift
│       ├── LocalLanguageModelPolishedGauntletLiveTests.swift
│       ├── LocalLanguageModelTests.swift
│       └── LocalLanguageModelVibePromptLiveTests.swift
└── KeyVoxTTS/
    ├── Package.swift
    ├── Sources/KeyVoxTTS/
    │   ├── CoreMLPredictionCompatibility.swift
    │   ├── HuggingFaceFileURL.swift
    │   ├── KeyVoxPocketTTSRuntime/
    │   │   ├── KeyVoxPocketTTSComputeModeController.swift
    │   │   ├── KeyVoxPocketTTSRuntime.swift
    │   │   ├── KeyVoxPocketTTSRuntime+Assets.swift
    │   │   ├── KeyVoxPocketTTSRuntime+WarmUp.swift
    │   │   └── KeyVoxPocketTTSStreamGenerator.swift
    │   ├── KeyVoxTTSAssetLayout.swift
    │   ├── KeyVoxTTSAudioFrame.swift
    │   ├── KeyVoxTTSChunkCompute.swift
    │   ├── KeyVoxTTSError.swift
    │   ├── KeyVoxTTSVoice.swift
    │   ├── KeyVoxTTSVoice+PlaybackGain.swift
    │   ├── KeyVoxVoiceSource.swift
    │   ├── PocketTTSAssetLoader.swift
    │   ├── PocketTTSChunkPlanner.swift
    │   ├── PocketTTSConstants.swift
    │   ├── PocketTTSFlowInference.swift
    │   ├── PocketTTSInferenceTypes.swift
    │   ├── PocketTTSInferenceUtilities.swift
    │   ├── PocketTTSKVCacheInference.swift
    │   ├── PocketTTSLogger.swift
    │   ├── PocketTTSModelFile.swift
    │   ├── PocketTTSModelMetadata.swift
    │   ├── PocketTTSModelSource.swift
    │   ├── PocketTTSMimiInference.swift
    │   ├── PocketTTSSpokenNumberNormalizer.swift
    │   ├── PocketTTSTextNormalizer.swift
    │   ├── Resources/Localizable.xcstrings
    │   ├── SentencePieceModelParser.swift
    │   └── SentencePieceTokenizer.swift
    └── Tests/KeyVoxTTSTests/
        ├── LinguisticAnalyzerTestCase.swift
        ├── PocketTTSChunkPlannerTests.swift
        └── PocketTTSSpokenNumberNormalizerTests.swift
```

## Current Runtime Map

### Shared Linguistic Analysis

- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/LinguisticAnalyzing.swift`
  - Defines the text, optional UTF-16 range, optional language, requested features, grouping, and result boundary used by all linguistic consumers.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/LinguisticAnalysisHealth.swift`
  - Validates token ranges and requested evidence against the effective caller range, while treating punctuation-only requested ranges as valid inconclusive results.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/HealthRoutingLinguisticAnalyzer.swift`
  - Keeps healthy native analysis primary, resolves the portable analyzer lazily after an unhealthy result, latches that route by normalized language, and reports the selected provider and reason.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/LinguisticAnalyzerFactory.swift`
  - Builds the shared health-routed analyzer and loads the perceptron and WordNet resources only when the normalized request language matches the configured portable language.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/PerceptronLinguisticAnalyzer.swift`
  - Supplies portable token boundaries and grammatical roles, with WordNet-backed lexical resolution where requested.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/CapitalizedSpellings.swift`
  - Looks up the bundled per-language list of words spelled only with capitals (`capitalized_spellings_<language>.txt`), shared by keyboard predictions in the typing language and dictation continuation casing, which uses the English list.
- `KeyVox iOS.xcodeproj/project.pbxproj`
  - The containing-app target copies `averaged-perceptron-tagger-eng` and `wordnet-3.0` into its bundle. The keyboard target has no ownership of these resources.

### Shared Runtime Infrastructure

- `Packages/KeyVoxModels/Sources/KeyVoxModels/WhisperBaseModelArtifact.swift`
  - Owns the shared Whisper Base revision, filename, download URL, and checksum. The iOS catalog adds its host-owned install layout and Core ML acceleration artifact.
- `Packages/KeyVoxModels/Sources/KeyVoxModels/ModelFileIntegrity.swift`
  - Streams model files through SHA-256 with byte progress while leaving download and install state with `ModelManager`.
- `Packages/KeyVoxState/Sources/KeyVoxState/StateValue.swift`
  - Keeps shared service state portable while mapping directly to `Published` and `ObservableObject` on Apple platforms; `WhisperService`, `ParakeetService`, `DictionaryStore`, and `PromotionCenter` use this boundary.
- `Packages/KeyVoxPromotions/Sources/KeyVoxPromotions/`
  - Owns campaign manifest decoding and retrieval, cached/bundled fallback, version and date eligibility, choosing the leading campaign and passing lasting campaigns' turns on each cold launch, persisted state, repository-cache refresh, and the published `PromotionCenter.currentCampaign` and `PromotionCenter.campaigns` values.
  - Reads the manifest leniently: a campaign that cannot be read, fails `PromotionCampaignValidator`, or repeats an earlier ID drops alone; an unreadable icon becomes the app icon; unreadable sharing and translations for one language fall back instead of dropping the campaign.
  - A campaign's button opens a web page or a named app screen, and its `showWhile` facts must all hold; the host's `PromotionAudience` lists the screens it can open and the facts that hold, and `PromotionCenter.updateFacts` re-selects when the facts change.
  - A campaign with `hideAfterAction` stops showing once `PromotionCenter.recordAction(forCampaignID:)` reports its button used, and a `dismissible` campaign stops showing once `PromotionCenter.dismissCampaign(withID:)` reports its close button used; `PromotionStateStore` remembers used campaigns per namespace, in user defaults or, for Android, in a file, and `PromotionUsedCampaignOptions` shows used campaigns or forgets them for debugging.
- `Packages/KeyVoxVoiceActivity/Sources/KeyVoxVoiceActivity/`
  - Owns the shared VAD protocol, standard configuration, Silero resource, actor-isolated detector, and speech-segment results used by Whisper and Parakeet, plus the live detector that follows speech probability window by window, and the whisper.cpp console filter it installs, for the iOS live meter.
- `Packages/KeyVoxVoiceActivity/Sources/KeyVoxSpeechRuntime/SpeechRuntime.swift`
  - Exposes the shared `whisper.cpp` runtime bridge consumed by both the VAD detector and `KeyVoxWhisper`.
- `Packages/KeyVoxVoiceActivity/Artifacts/`
  - Holds the vendored `whisper.xcframework`, built from release source with prebuilt Metal kernels by `build-whisper-xcframework.sh`, and its provenance README.

### App Lifecycle and Composition

- `KeyVox iOS/App/Lifecycle/KeyVoxiOSApp.swift`
  - SwiftUI app entry point.
  - Injects all app-wide environment objects.
  - Registers model-download background tasks.
  - Publishes whether the app is in front to the keyboard through `KeyVoxIPCBridge`, set on `.active` and cleared on `.inactive` and `.background`.
  - Handles scene activation/background callbacks for transcription recovery, adopting the latest transcription and weekly word stats a keyboard-recorded dictation left in shared storage, model recovery, onboarding keyboard-tour arming, Dictation Shortcut intro scheduling, shortcut-route consumption, the KeyVox Clips handoff to the keyboard, and Dictation/Speak/Vibes download transport handoffs.
  - Starts Dictation, Speak, and Vibes foreground-to-background handoffs during `.inactive`, while the app still has foreground execution time, and hands unfinished transfers back during `.active`.
  - Consumes any cold-launch URL route that was captured before SwiftUI rendered and pre-presents `ReturnToHostView` without animation before routing `keyvoxios://record/start`.
  - Ignores the KeyVox Speak setup and KeyVox Vibes sheet routes while onboarding is showing.
  - Asks `OnboardingStore` to resolve its persisted state on every scene-phase change and again when protected data becomes available.
- `KeyVox iOS/App/Composition/DictationLinguisticAnalyzer.swift`
  - Builds the health-routed linguistic analyzer for dictation, which the Speak AU extension also builds for PocketTTS chunk planning; the app and each extension pass the folder that holds the portable resources.
- `KeyVox iOS/App/Composition/SharedPaths.swift`
  - Centralizes rooted app-group, cache, and install filesystem locations used by app-owned services.
- `KeyVox iOS/App/Shortcuts/KeyVoxSpeakShortcutIntent.swift`
  - The `Speak Anywhere` audio-playback App Intent behind the bundled Speak Anywhere shortcut and the Speak in KeyVox App Shortcut, with an optional `Text` input.
  - Hands each run to `ShortcutSpeakCoordinator`, and continues in the app when the coordinator hands the request to it: on iOS 26 and later without a confirmation, and before iOS 26 through a request to continue in the foreground.
- `KeyVox iOS/App/Shortcuts/ShortcutSpeakCoordinator.swift`
  - Plays text passed in without the app, and keeps the action running until that request plays, fails, or 30 seconds pass; only the started request's own state counts, including Speak replaying the same text and voice under the earlier request, so another request's playback is never taken for it.
  - Publishes `playedRunCount`, the number of runs that led to Speak playing, which the Speak Anywhere Try It page watches to show that the shortcut worked: a run that started playing without the app, and a run handed to the app once Speak starts playing something it was not already playing when the run was handed over.
  - Reports a run as busy, without starting it or handing it to the app, while a recording or Speak command is still starting, and as failed, with Speak's error when there is one, when the request stops before it plays; the intent throws both as errors the Shortcuts app shows, as the dictation shortcut does.
  - Hands a run to the app by staging the `keyvoxios://tts/speak-anywhere` route, with the text as a shared `KeyVoxTTSRequest` when there is any: without text, so the app reads the clipboard in front, and when Speak cannot start a new Speak yet, so the app shows why.
- `KeyVox iOS/App/Shortcuts/ToggleKeyVoxDictationIntent.swift`
  - Background-capable audio-recording App Intent that starts or stops the shared KeyVox dictation session without foregrounding the containing app.
  - Returns no value when recording begins or no speech is detected, and returns only completed transcript text when stopping succeeds.
  - Exposes the optional `Release Mic Immediately` parameter, which defaults off.
- `KeyVox iOS/App/Shortcuts/ShortcutDictationCoordinator.swift`
  - Maps the shared transcription state into idle, recording, and busy shortcut outcomes without becoming a second recording owner.
  - Prepares Live Activity support before shortcut recording begins, routes start/stop commands into `TranscriptionManager`, and maps typed command results into App Intent outcomes.
  - Reports whether recording actually started when completing Live Activity preparation, and releases the microphone on stop whenever no Live Activity is showing, even when `Release Mic Immediately` is off.
- `KeyVox iOS/App/Shortcuts/BundledShortcutInstaller.swift`
  - Hands a signed shortcut bundled with the app to the Shortcuts app by file name, for both bundled shortcuts.
  - Opens the shortcut file directly on supported system releases and presents the standard share sheet on earlier releases, including popover anchoring for regular-width layouts.
- `KeyVox iOS/App/Shortcuts/DictationShortcutInstaller.swift`
  - App-owned installer handoff used by the onboarding and Settings guide for the signed bundled dictation workflow; names the shortcut for `BundledShortcutInstaller` and words its errors.
- `KeyVox iOS/App/Shortcuts/SpeakAnywhereShortcutInstaller.swift`
  - Installer handoff for the signed bundled Speak Anywhere shortcut, used by the Speak Anywhere steps; names the shortcut for `BundledShortcutInstaller` and words its errors.
- `KeyVox iOS/App/Shortcuts/SpeakAnywhereSetupController.swift`
  - Runs the Speak Anywhere steps' two actions, Add Shortcut and Open Settings, through injected closures, remembers that each was asked for while the steps are open, and holds the error a failed action reports.
  - Owned by whichever view shows the steps: the Speak sheet or the Speak settings cover.
- `KeyVox iOS/App/Shortcuts/DictationShortcutSettingsOpener.swift`
  - Main-actor system Settings handoff used by the guided Action Button setup pages of the dictation shortcut guide and the Speak Anywhere steps.
- `KeyVox iOS/App/Shortcuts/DictationShortcutSetupIntroController.swift`
  - App-owned one-time presentation state for showing the full Dictation Shortcut guide to existing users on an eligible launch.
  - Defers presentation until onboarding is already complete, records handled state, and takes priority over automatic KeyVox Vibes and KeyVox Speak introductions.
- `KeyVox iOS/App/Shortcuts/KeyVoxSpeakShortcutsProvider.swift`
  - Registers the Toggle Dictation and Speak in KeyVox App Shortcuts and their phrases surfaced in the Shortcuts system. Speak in KeyVox runs the Speak Anywhere action without text, so it opens the app to speak the clipboard, and its title sets it apart from the Speak Anywhere shortcut, which plays without the app.
- `KeyVox iOS/App/Lifecycle/AppDelegate.swift`
  - Receives background `URLSession` callbacks and routes each configured session identifier to its owning Dictation, Speak, or Vibes model manager.
  - Ends the session Live Activity through the Live Activity coordinator when the app is terminated.
- `KeyVox iOS/App/Lifecycle/AppFirstLaunchStore.swift`
  - Records, once, when KeyVox first opened on this device and answers that date for the review request and the Speak re-invite. It keeps the review request's stored key, so the dates recorded before it carry on. The Transcription AU target compiles it too, for the review request store it records dictations through.
- `KeyVox iOS/App/Lifecycle/AppSceneDelegate.swift`
  - Captures cold-launch scene connection URLs before the first root render and forwards them into the launch-route store.
- `KeyVox iOS/App/Routing/AppLaunchRouteStore.swift`
  - Small launch-scoped routing owner for early cold-start URL presentation and later route consumption.
- `KeyVox iOS/App/Routing/KeyVoxURLRoute.swift`
  - Typed app route surface for cold-start recording, copied-text playback, the Speak Anywhere run the app finishes (`keyvoxios://tts/speak-anywhere`), keyboard-originated KeyVox Speak setup, locked KeyVox Vibes launches, Vibes trial-start launches, keyboard-originated missing-model recovery, and `keyvoxios://scratch`.
- `KeyVox iOS/App/Routing/KeyVoxURLRouter.swift`
  - App-owned URL parsing and route dispatch owner for record, TTS, KeyVox Speak setup, locked Vibes, Vibes trial-start, model recovery, and return-to-host flows.
  - Answers `keyvoxios://tts/setup` with the same KeyVox Speak help presentation the Home screen uses, chosen from whether Speak assets are installed.
  - Starts Speak for the copied-text route and for the Speak Anywhere route the same way, telling `AudioModeCoordinator` which one asked.
  - Routes `keyvoxios://scratch` through `AppTabRouter.openScratch()`, the same entry point as the leading Home toolbar button.
- `KeyVox iOS/App/PageStorage/`
  - `AppDatabase.swift` is the app's one handle on the KeyVox database (`Packages/KeyVoxSync`), shared by Scratch and Clips: it opens `KeyVoxData.sqlite` in the App Group the first time a store loads and starts iCloud sync on it then.
  - `ScratchStore.swift` loads the newest Scratch record, saves each edit, and after a merge deletes every Scratch older than the newest and reloads.
  - `ClipStore.swift` loads every clip, newest first, orders starred clips that share a position by their identifiers, and creates, edits, deletes, stars, unstars, and reorders clips, saving each change and reloading after a remote merge. A new clip takes its shape and color from `ClipLookAssigner`, a clip that is not stored yet is created only once it has text, and starring, unstarring, deleting, and reordering go through `StarredClipOrder`, whose order is saved as each starred clip's starred position. It saves an order the keyboard's Clips drawer left for the starred clips when it loads and when the keyboard says it left one.
  - `ClipsKeyboardHandoff.swift` writes the starred clips, in their order, and Scratch's text to the App Group file the keyboard's Clips drawer reads, through `KeyVoxIPCBridge`, whenever any of them changes, and loads both stores each time the app comes to the front.
- `KeyVox iOS/App/Promotions/IOSPromotionScreen.swift`
  - The app screens a promotion's button can open, by the names campaigns use: Keyboard settings, Keyboard settings at the Classic Theme or Compact Keys setting, Keyboard languages, Keyboard toolbar, and the iPhone Settings app.
- `KeyVox iOS/App/Promotions/IOSPromotionScreenOpener.swift`
  - Opens a promotion screen: Settings pages through `AppTabRouter.openSettings(path:)`, and the iPhone Settings app through `DictationShortcutSettingsOpener`.
- `KeyVox iOS/App/Promotions/IOSPromotionFact.swift`
  - The facts campaigns can show while, read from `AppSettingsStore` and `AppHingePresence`: the keyboard types in one language, uses its default theme, or has Compact Keys off, and the device has a hinge; publishes them whenever the settings or the hinge state change.
- `KeyVox iOS/App/Composition/AppServiceRegistry.swift`
  - Main composition root.
  - Builds dictionary, onboarding, settings, App Store review-request state, weekly stats, app haptics, the shared app-tab router, Whisper, Parakeet, the active-provider router, post-processing, dictation model management, local Vibes model management, local Vibes inference, keyboard bridge, transcription, Shortcut dictation coordination, Dictation Shortcut intro state, KeyVox Vibes style rewrite coordination, PocketTTS runtime services, the TTS unlock gate, KeyVox Vibes purchase/trial state, the KeyVox Speak and Vibes intro controllers, the Scratch page store (`ScratchStore`), the clip store (`ClipStore`), the handoff of both to the keyboard (`ClipsKeyboardHandoff`), the App Store update coordinator, iCloud sync, Live Activity, and URL-routing services.
  - Applies the persisted Whisper language when the service is created and keeps later device-local language changes synchronized with `WhisperService`.
  - Creates one health-routed linguistic analyzer from containing-app resources and injects it into Whisper continuation analysis, `TranscriptionPostProcessor`, the local Vibes transformer, and `PocketTTSEngine`.
  - Creates the iOS `PromotionCenter` with the current app version, iOS audience, the screens in `IOSPromotionScreen`, the facts from `IOSPromotionFact`, the debug options for used promotions, App Group defaults, and runtime-selected bundled or remote manifest source, and updates the facts whenever the settings or the hinge state change.
  - Owns the app's single `AppHingePresence`.
  - Creates `OnboardingStore` with the current protected-data availability, and tells `CloudSyncCoordinator` to treat the install as existing while onboarding state is still unresolved so an unreadable launch is never seeded as a fresh dictionary install.
  - Normalizes the persisted active provider back to a ready model when install state changes.
  - Builds `PocketTTSEngine` on `FallbackPocketTTSEngineRuntime`, with `SpeakAUPocketTTSRuntime` as the primary and `InProcessPocketTTSEngineRuntime` as the fallback.
  - Normalizes copied-text playback voice selection when PocketTTS install state changes, but does not prewarm PocketTTS; `TTSManager` owns runtime prewarm, preparation, and teardown.
- `app-update-policy.json`
  - Public minimum-supported-version manifest consumed by the iOS update service.
  - The App Store remains the latest-version source; this file only controls forced-update eligibility.
- `KeyVox iOS/App/AppUpdate/`
  - Isolated update module for App Store release lookup, policy-manifest fetch, version comparison, cached decision state, cold-launch reminder behavior, and App Store opening.
- `KeyVox iOS/App/KeyVoxSpeak/KeyVoxSpeakIntroController.swift`
  - App-owned post-onboarding KeyVox Speak intro owner.
  - Tracks whether the intro has been seen, whether the user has already used KeyVox Speak organically, the deferred next-eligible-launch flag, and the four development-only force-presentation paths: the full intro, the faster intro, and each re-invite variant, with the first of those winning when several are asked for.
  - Presents the full intro (`IntroPresentation.full`: Speak's pages, then the Speak Anywhere steps) to people who have neither seen the intro nor used Speak; otherwise presents the one-time `IntroPresentation.fasterIntroduction` sheet (the faster page, then the Speak Anywhere steps) when the shared Speak engine is installed (read through an injected closure backed by `PocketTTSModelManager`) and the faster intro has not been seen; otherwise presents the one-time `IntroPresentation.reinvite` sheet (the faster page, Scene A for people who never used Speak, the setup page, then the Speak Anywhere steps) when the re-invite has not been seen and the engine is not installed. All three use the same delayed automatic-presentation slot.
  - `AppServiceRegistry` calls `settleOneTimeSheetAudiences` at launch, once the Speak engine's install state is known, so the faster intro's and the re-invite's audiences are settled once, at the first launch of this version. For the faster intro, anyone who had not seen the intro or used Speak with the engine installed is marked as having seen it, so people who set up Speak later never get it. For the re-invite, anyone outside `KeyVoxSpeakReinvitePolicy`'s audience, a new install included, is marked as having seen it; the first-launch date comes from `AppFirstLaunchStore` through an injected closure. A forced intro never replaces the pages of a sheet that is already open.
  - Closes an open sheet when Speak starts, except a sheet with the Speak Anywhere Try It page, which asks for Speak to be started while it is open, and the paste page on its own, which shows only once.
  - Marks the faster intro and the re-invite seen whenever a presentation that includes the Speak Anywhere steps is finished or dismissed, so people who go through the new setup never get either later.
- `KeyVox iOS/App/KeyVoxSpeak/KeyVoxSpeakReinvitePolicy.swift`
  - Pure rule for the Speak re-invite's audience: seen the Speak intro, no shared Speak engine installed, and a first launch at least `minimumAppAge` (four weeks) earlier.
  - Shows the paste page on its own (`IntroPresentation.pasteSetup`) once: `SpeakClipboardReader` reports the first Speak read during which iOS asks to paste (only a read of text copied in another app, while Paste from Other Apps is set to Ask, makes iOS ask, and only then does iOS add Paste from Other Apps to KeyVox's page in Settings), so people who already allow pasting never see it; the sheet becomes due when KeyVox next goes to the background, and it presents through the intro's delayed slot on the first later activation that reaches the Speak controller (the app gives that activation to the dictation shortcut guide or the Vibes intro first when either wants it, and an automatic Speak intro already scheduled keeps the slot). On that activation it is checked before the intro's own conditions and waits while onboarding or the return-to-host screen shows, and it waits to appear until a Speak under way shows the check mark on its transport button (`TTSManager.isWaitingForBackgroundSafeCheckmark`). Finishing or dismissing it marks it seen.
  - Presents the KeyVox Speak help sheet through `KeyVoxSpeakFlowRules.helpPresentation` for both the Home help action and the keyboard's Speak setup route, with the paste page only once iOS has asked to paste during a Speak read (the paste sheet is waiting for KeyVox to go to the background, is due, or has been seen).
- `KeyVox iOS/App/KeyVoxSpeak/SpeakClipboardReader.swift`
  - Reads the clipboard for `TTSManager`'s copied-text playback and reports when iOS asked to paste during the read: iOS holds the read until the person answers its paste pop-up, so a read of text copied in another app that lasts at least `pastePromptMinimumReadDuration` (half a second; a read without the pop-up returns in milliseconds) counts as one the pop-up held. Text copied in another app is told apart this way: the clipboard's change count is stored when KeyVox goes to the background, a different count when KeyVox comes back (checked on the activation or the first read, whichever comes first) means the contents changed while KeyVox was away and is stored as copied in another app (both counts kept across launches), and a read is text copied in another app only while that count is unchanged and the clipboard has text, so KeyVox's own Copy buttons and anything copied since it came back never count.
- `KeyVox iOS/App/KeyVoxSpeak/SpeakClipboardPasteboard.swift`
  - The clipboard surface `SpeakClipboardReader` reads (`changeCount`, `hasStrings`, `string`), adopted by `UIPasteboard` and faked in tests; only `string` reads what was copied.
- `KeyVox iOS/App/KeyVoxSpeak/TTSPurchaseController.swift`
  - App-owned one-time unlock and daily-usage owner for copied-text playback.
  - Loads the placeholder StoreKit non-consumable product, owns purchase and restore flows, caches last-known unlock state, tracks two free new speaks per local day, and exposes the shared unlock-sheet presentation state.
- `KeyVox iOS/App/KeyVoxSpeak/TTSAudioShareController.swift`
  - Share state for a saved Speak's audio: makes the file off the main thread through `TTSShareableAudioFile`, publishes that it is preparing, and hands the file's location to the share sheet, which clears it when it closes. A file that could not be made gives the warning haptic and shows no sheet.
- `KeyVox iOS/App/KeyVoxVibes/KeyVoxVibesIntroController.swift`
  - App-owned cold-launch intro owner for the KeyVox Vibes presentation flow.
  - Mirrors the KeyVox Speak deferred-launch pattern, refuses to present over onboarding, return-to-host, or recording launches, and can reserve a usage-only scene path for future help entry points.
- `KeyVox iOS/App/KeyVoxVibes/KeyVoxVibesAccessMatrix.swift`
  - Semantic access/model-state matrix for the Style tab Vibes card.
  - Resolves access state plus local Vibes AI availability into card content, visible control, card action, destination start scene, dynamic text class, and destination CTA without coupling tests to display copy.
- `KeyVox iOS/App/KeyVoxVibes/KeyVoxVibesPurchaseController.swift`
  - App-owned unlock and local trial state owner for KeyVox Vibes.
  - Loads the Vibes StoreKit non-consumable product, owns purchase and restore flows, caches unlock state, records the versioned local trial start date, reads the shared trial duration policy, exposes `canUseVibes`, and forces selected Vibe back to `None` when access expires.
- `KeyVox iOS/App/KeyVoxVibes/KeyVoxVibesTrialPolicy.swift`
  - Shared source of truth for the KeyVox Vibes local trial duration used by the app, keyboard extension, trial copy, and tests.
- `KeyVox iOS/App/KeyVoxVibes/KeyVoxVibesTrialRemainingTimeFormatter.swift`
  - Formats Vibes trial durations for UI copy with adaptive days/hours/minutes output while leaving each view responsible for its own surrounding sentence.
- `KeyVox iOS/App/Purchases/StoreUnlockStore.swift`
  - Shared StoreKit non-consumable loading, purchase, restore, and entitlement abstraction used by both KeyVox Speak and KeyVox Vibes purchase controllers.
- `KeyVox iOS/App/Presentation/KeyVoxSpeakFlowRules.swift`
  - Pure scene-selection and scene-fallback rules shared by the intro sheet, unlock sheet, and the Home help presentation path so branch coverage stays deterministic in tests.
  - A help presentation ends on the paste scene when the caller says iOS has asked to paste, and none shows the Speak Anywhere steps, including the one that otherwise matches the full intro. When the setup scene is hidden after the voice becomes ready, the selection moves to the next scene still shown (the paste scene, when present) before falling back to scene B.
  - An intro shows only the Speak Anywhere steps the device shows, leaving the Action Button steps out on a device without an Action Button; when the system reports a hinge while one of those steps is showing, the selection moves to the next scene still shown, Try It.
  - Decides when the paste scene's bottom button opens Settings (until the person returns from Settings) and which scene's finishing action the last page uses (the last of Speak's own scenes, before the Speak Anywhere steps and the paste scene, whichever of those is last; the paste page on its own has none, so it finishes with Speak Now).
- `KeyVox iOS/App/Presentation/SpeakAnywhereSetupFlowRules.swift`
  - Pure rules for the button under each Speak Anywhere step: the guided action in the Speak sheets, where Add Shortcut and Open Settings each become Next once asked for, and the action in the Speak settings cover, which only Add Shortcut and Action Button Shortcut Selection have.
- `KeyVox iOS/App/Presentation/InlineWarningRules.swift`
  - Pure warning-visibility rules shared by onboarding, KeyVox Speak setup, Home copied-text playback, and Settings install surfaces so Wi-Fi warning coverage stays deterministic in iOS tests.
- `KeyVox iOS/App/Presentation/ApproximateDownloadSize.swift`
  - Holds the approximate download sizes shown before model and engine downloads, takes each Speak voice's size from `PocketTTSModelCatalog`, and writes them with the user's language's byte units.
- `KeyVox iOS/App/Presentation/AppTypography.swift`
  - App-wide typography helpers for SwiftUI surfaces that should share the same app font treatment.
- `KeyVox iOS/App/Presentation/SetupVideoCaption.swift`
  - Decides whether setup videos show a translated caption: only when the app shows a language other than the one the videos' English words were made in.
- `KeyVox iOS/App/Presentation/KeyboardObserver.swift`
  - App-side keyboard-presentation observer used by text-entry flows such as onboarding and dictionary editing.
  - Reports how much of KeyVox's window the keyboard covers, which is less than its full height, or nothing, when the window ends above the keyboard on iPad.
- `KeyVox iOS/App/Presentation/AppActionButtonPresence.swift`
  - The app's single source of whether the device has an Action Button: not an iPad and no hinge, from `AppDevice.isPad` and `AppHingePresence.hasHinge`. Views read it as `hasActionButton` on the `AppHingePresence` environment object, so the setup pages and copy that teach the Action Button follow a hinge the system reports after launch.
- `KeyVox iOS/App/Presentation/AppDevice.swift`
  - Single device-idiom check for the layout and copy that differ on iPad.
- `KeyVox iOS/App/Presentation/AppForegroundWindow.swift`
  - Resolves the key window of KeyVox's foreground-active scene, shared by keyboard-coverage measurement and the Shortcut installer's share-sheet presentation.
- `KeyVox iOS/App/Presentation/AppHingePresence.swift`
  - The app's single source of whether the device has a hinge: on iOS 27.1 and later it attaches a `UIHingeInteraction` to KeyVox's key window, the one already in the foreground when it is created or the first to become key, moving it only once that window leaves its scene, and publishes `hasHinge` from the interaction's updates; it stays false on earlier systems and until the system reports a hinge.
- `KeyVox iOS/App/Stats/WeeklyWordStatsStore.swift`
  - App-owned local weekly usage aggregator consumed by Home, settings-adjacent surfaces, and Live Activity mirroring.
  - Adopts the snapshot persisted in the shared defaults before recording and when the app becomes active, so words the Transcription AU extension recorded are kept.
- `KeyVox iOS/App/Feedback/AppHaptics.swift`
  - App-owned UIKit haptic emitter injected through the SwiftUI environment.
- `KeyVox iOS/App/Feedback/AppHapticsDecisions.swift`
  - Pure decision helpers for onboarding step completion, tab selection, edge-swipe, session-toggle, and dictionary-save haptics.
- `KeyVox iOS/App/AppReview/AppReviewRequestPolicy.swift`
  - Pure StoreKit review eligibility rule: onboarding completed before the current launch, an installation older than the eligibility window, a successful dictation inside that window, and no earlier request for the current version.
- `KeyVox iOS/App/AppReview/AppReviewRequestStore.swift`
  - App-owned defaults persistence for the last successful dictation date, recorded through the app registry's successful-dictation callback and by `TranscriptionAUServiceRegistry` after a Transcription AU dictation, and the last requested version; reads the first-launch date from `AppFirstLaunchStore`.
- `KeyVox iOS/App/AppReview/AppReviewRequestCoordinator.swift`
  - Schedules a delayed review request only while the main interface is presented without a competing presentation or update-prompt refresh, suppresses requests for the rest of an activation once something competes, and cancels pending work when the app leaves active.
- `KeyVox iOS/App/Presentation/AppReviewRequestBlockingPreference.swift`
  - SwiftUI preference that lets descendant presentations block the review request.

### Onboarding and Root Routing

- `KeyVox iOS/Views/AppRootView.swift`
  - Root router for launch hold vs return-to-host vs onboarding overlay vs main app.
  - Holds on the launch route until both the initial launch context and the onboarding store's persisted state are resolved.
  - Keeps `MainTabView` mounted under the onboarding overlay so onboarding can fade into the live shell without re-rooting the scene tree.
  - Suppresses `ReturnToHostView` whenever onboarding is active or was just completed during the same launch.
  - Owns the automatic existing-user Dictation Shortcut guide plus post-onboarding KeyVox Speak and KeyVox Vibes intro sheets, all gated to the true `.main` route.
  - Gives the unhandled Dictation Shortcut guide first priority, then KeyVox Vibes, then KeyVox Speak, deferring lower-priority introductions to later eligible launches.
  - Also owns the system update alert presentation and keeps update prompts scoped to the `.main` route so launch-hold, onboarding, and return-to-host flows remain uninterrupted.
- `KeyVox iOS/App/Onboarding/OnboardingStore.swift`
  - Persisted onboarding state for welcome, language selection, the Dictation Shortcut setup handoff, the keyboard language step, keyboard setup/tour continuation, and full completion.
  - Owns the selected onboarding language separately from completion so returning to the picker restores the exact checkmark.
  - Also owns launch-scoped route flags, forced onboarding/Shortcut setup entry, pending keyboard, keyboard language, and Shortcut setup state, and post-completion suppression.
  - Records the keyboard-tour handoff when the keyboard language step continues to keyboard enablement and arms it when the KeyVox keyboard becomes enabled in system settings.
  - Publishes `hasResolvedPersistentState`: when protected data is unavailable at launch and no completion value can be read, it defers to a later resolution that rereads the persisted onboarding values without writing them back.
- `KeyVox iOS/Views/Onboarding/OnboardingFlowView.swift`
  - Stack-based onboarding router: welcome -> language -> setup -> Dictation Shortcut setup -> keyboard languages -> keyboard enablement -> keyboard tour.
  - Keeps earlier screens mounted so forward routes slide over them and back navigation restores their existing state.
- `KeyVox iOS/Views/Onboarding/OnboardingLanguageScreen.swift`
  - Searchable Whisper-language picker, including Auto Detect, before model setup and from Dictation settings, drawn by the shared `LanguageListScreen` with one language checked at a time.
  - Persists the selected language through `OnboardingStore` and `AppSettingsStore`, dismisses search focus before advancing, and restores interaction when the setup route returns to it.
- `KeyVox iOS/Views/Onboarding/OnboardingSetupScreen.swift`
  - Whisper Base download and microphone-permission prerequisite screen.
  - Gates the combined keyboard-and-Shortcut setup handoff until both prerequisites are complete, while allowing them to proceed in parallel.
  - Starts the guided Dictation Shortcut route; keyboard system settings are handled later by `OnboardingEnableKeyboardScreen`.
  - Uses app-owned haptics for warning/success step feedback.
- `KeyVox iOS/Views/DictationShortcutSetup/DictationShortcutSetupOnboardingView.swift`
  - Controlled onboarding flow over the device's setup steps (all eight on a device with an Action Button, the two non-Action Button steps on iPad and devices with a hinge, from `AppActionButtonPresence`) with back, Skip, bottom CTA, and non-interactive shared page indicator behavior.
  - Installs the bundled Shortcut from Add Shortcut, opens system Settings from Action Button Shortcut Selection, and hands off to the keyboard language step from Skip and from the final step once its own action is done: Action Button Demo Handoff with an Action Button, Add Shortcut without one.
  - Treats the final step as done when it reopens there after the keyboard language step.
  - Moves to the final step when the system reports a hinge while an Action Button step is showing.
- `KeyVox iOS/Views/DictationShortcutSetup/DictationShortcutSetupBrowsingView.swift`
  - Swipeable reuse of the same device-specific steps for the one-time existing-user introduction and the Settings reference guide, shown in `ShortcutSetupPagerView`; like onboarding, it moves to the final step when the system reports a hinge while an Action Button step is showing.
  - Existing-user mode retains guided CTAs and Finish; Settings mode limits actions to Add Shortcut and Open Settings while allowing free step browsing and close.
- `KeyVox iOS/Views/DictationShortcutSetup/ShortcutSetupPagerView.swift`
  - The swipeable guide shell shared by the dictation shortcut guide's browsing presentations and the Speak Anywhere settings cover: each page above its own action slot, the page dots under them with one-page previous/next navigation, and an optional close button in the navigation bar.
- `KeyVox iOS/Views/DictationShortcutSetup/ShortcutSetupPagingView.swift`
  - The pager itself, shared by the guide shell and the Speak sheet: full-width pages swiped one at a time that are not clipped, so a page's video runs on past the bottom of the pager behind whatever sits under it.
  - Sizes each page to the full screen width with the safe-area padding inside the page so neighboring pages never show beside the current one, and keeps the navigation bar from minimizing on scroll where the system supports that behavior.
- `KeyVox iOS/Views/DictationShortcutSetup/ShortcutSetupNavigationBar.swift`
  - The guide's navigation bar: inline, with no title or background, and the close button when the guide can be closed. The Speak sheet carries the same bar, empty and unseen, only to learn how far down its sheet the guide starts a video.
- `KeyVox iOS/Views/DictationShortcutSetup/DictationShortcutSetupPage.swift`
  - Ordered setup-step model, semantic step identifiers, accessibility descriptions, and single source of truth for the eight bundled video asset names and viewport dimensions.
  - Owns the steps shown on a device, leaving the Action Button steps out on a device without an Action Button, plus each step's position and next/previous step among them, and the step a guide moves to when its step stops being shown.
- `KeyVox iOS/Views/DictationShortcutSetup/DictationShortcutSetupPageView.swift`
  - Shared per-step presentation that shows `ShortcutIntroView` for the intro step and `ShortcutSetupVideoPageView` for every other step.
- `KeyVox iOS/Views/DictationShortcutSetup/ShortcutIntroView.swift` and `ShortcutIntroPurpose.swift`
  - The intro page that opens both the dictation shortcut guide and the Speak Anywhere steps; its purpose sets the title and the any-app row, and everything else on the page is shared. On a device without an Action Button its subtitle and rows leave the Action Button out.
- `KeyVox iOS/Views/DictationShortcutSetup/ShortcutSetupVideoPageView.swift`
  - The video page layout shared by the dictation shortcut guide and the Speak Anywhere steps: the video at the top of the page across its width in the reusable video viewport; on iPad the video is also kept no taller than the page.
  - In a translated app, shows the video's sentence as a caption under the video, fades the video's bottom edge above it, and hides the video from VoiceOver so the sentence is read once.
- `KeyVox iOS/Views/DictationShortcutSetup/DictationShortcutSetupVideoView.swift`
  - Active-page looping playback wrapper for the transparent Shortcut/Action Button instructional media.
- `KeyVox iOS/Views/Components/App/AppPageIndicator.swift`
  - Shared page-count/selection presentation with optional one-page previous/next navigation, or with page selection where tapping a dot jumps to its page, and VoiceOver adjustable actions.
- `KeyVox iOS/Views/Components/App/AppHighlightGlow.swift`
  - A soft yellow outline and glow around a card, shown while active, to point the user at it.
- `KeyVox iOS/Views/Components/App/ViewDidAppearObserver.swift`
  - Calls an action each time its screen finishes appearing, after any push animation ends, for work a screen cannot do while it slides in.
- `KeyVox iOS/Views/Components/LoopingVideoPlayer.swift`
  - Reusable bundled-video player with readiness binding and explicit play/pause control.
  - Pauses and seeks inactive pages to the start, restarts when they become active, and resumes active playback after app activation.
- `KeyVox iOS/Views/Onboarding/OnboardingKeyboardLanguagesScreen.swift`
  - Onboarding step between the Shortcut guide and keyboard enablement: a title and instructions over the shared keyboard language settings (`KeyboardLanguagesSettingsContent`), with Continue moving on to keyboard enablement and Back returning to the Shortcut guide on the page the user left it.
- `KeyVox iOS/Views/Onboarding/OnboardingEnableKeyboardScreen.swift`
  - Dedicated screen after the keyboard language step that demonstrates enabling the KeyVox keyboard and Full Access, opens app keyboard settings, resumes into the keyboard tour when enablement is detected, and returns to the keyboard language step from Back.
  - In a translated app, shows a caption under the video that names the Keyboards and Allow Full Access steps in the user's language.
- `KeyVox iOS/Views/Onboarding/Tour/OnboardingKeyboardTourSceneAView.swift`
  - Keyboard tour's first scene: the keyboard-list video, plus in a translated app a caption under it; the video gives up height first so the caption stays above the input bar on short screens.
- `KeyVox iOS/Views/Components/App/SetupVideoCaptionView.swift`
  - Shared centered caption line used under setup videos in a translated app.
- `KeyVox iOS/Views/Onboarding/OnboardingStepRow.swift`
  - Shared onboarding setup card row with step state, optional action button, trailing status content, and extra content below the description.
  - Keeps the onboarding setup presentation consistent while the screen owns step-specific button state and copy.
- `KeyVox iOS/Views/Components/ModelDownloadProgress.swift`
  - Reusable onboarding download progress bar with the app accent styling and an optional percent label.
- `KeyVox iOS/Views/KeyVoxSpeak/TTSUnlockSheetView.swift`
  - Thin unlock-mode wrapper around the shared KeyVox Speak sheet surface used by the copied-text playback purchase flow.
- `KeyVox iOS/Views/Onboarding/Tour/OnboardingKeyboardTourScreen.swift`
  - Full-screen post-Settings handoff screen that autofocuses a text field and keeps the input pinned above the keyboard.
  - Advances through three tour scenes (`a`, `b`, `c`) and only enables the final completion action after the KeyVox keyboard has been shown and a first non-empty transcription has completed.
  - Completes onboarding directly when the final `Finish` action runs.
- `KeyVox iOS/App/Onboarding/OnboardingKeyboardTourState.swift`
  - Small state machine that drives tour scene A/B/C progression and completion gating.
- `KeyVox iOS/App/Onboarding/OnboardingKeyboardAccessProbe.swift`
  - App-side probe for keyboard enablement, keyboard presentation, and keyboard-reported Full Access confirmation.
- `KeyVox iOS/App/Onboarding/OnboardingMicrophonePermissionController.swift`
  - App-side microphone permission surface for onboarding.
- `KeyVox iOS/App/Onboarding/OnboardingDownloadNetworkMonitor.swift`
  - Cellular vs non-cellular detection for onboarding download copy.
- `KeyVox iOS/App/Onboarding/RuntimeFlags.swift`
  - Reads `KEYVOX_FORCE_ONBOARDING`, `KEYVOX_FORCE_DICTATION_SHORTCUT_SETUP`, `KEYVOX_FORCE_KEYVOX_SPEAK_INTRO`, `KEYVOX_FORCE_KEYVOX_SPEAK_FASTER_INTRO`, `KEYVOX_FORCE_KEYVOX_SPEAK_REINVITE_NEVER_USED`, `KEYVOX_FORCE_KEYVOX_SPEAK_REINVITE_USED_BEFORE`, the other copied-text playback/Vibes development flags, promotion preview flags and the flags that show or forget used promotions, and the debug-only `KEYVOX_FORCE_FRESH_DICTIONARY_INSTALL` flag from the process environment.

### Shared State, IPC, and Session Surfaces

- `KeyVox iOS/App/Integration/KeyVoxIPCBridge.swift`
  - Source of truth for App Group defaults keys, the latest published transcription with its utterance ID and selected style identifier (kept until a new one replaces it, and marked as an earlier dictation's when a new dictation starts so keyboard reads of the current result skip it), TTS playback state and request state, language-preserving style rewrite IPC request/response storage, replay-related shared request storage, shortcut-staged pending route storage, keyboard onboarding presentation/access timestamps, whether the app is in front, shared live-meter file transport, keyboard settings-change signaling, and Darwin notification names.
  - Does not carry app-update state; required updates stay inside the containing app and do not change keyboard dictation availability.
- `KeyVox iOS/App/Integration/KeyVoxIPCBridge+Clips.swift`
  - The KeyVox Clips part of the bridge, compiled by the containing app and the keyboard only: the app writes the starred-clips snapshot file (`Clips/starred-clips.json`) and takes the starred order the keyboard left; the keyboard reads the snapshot, leaves a new starred order, and posts the notification that says it did.
- `KeyVox iOS/App/Integration/KeyVoxTTSRequest.swift`
  - Dependency-free shared copied-text playback request model and enums used by both the containing app and share extension to keep the JSON handoff contract compile-time safe.
- `KeyVox iOS/App/iCloud/UserDefaultsKeys.swift`
  - Includes onboarding language completion/selection, pending Dictation Shortcut setup, and one-time Shortcut guide handled-state keys.
  - Includes the app-owned cached TTS unlock state plus the local day token and free-speak usage count used by the phase-one copied-text playback gate.
  - Also includes the post-onboarding KeyVox Speak intro keys for seen-state, feature-used state, the deferred next-eligible-launch flag, the one-time faster-intro and re-invite seen-states, the shared first-launch date, and the app-owned cached update decision keys used for cold-launch reminders.
  - Also includes the KeyVox Vibes style-selection keys used by both `AppSettingsStore` and the keyboard extension's Vibes selector.
  - Also includes the shared Compact Keys availability and active-mode keys, the Split Keyboard setting and whether the user left the keyboard split or joined, and the keyboard theme key used by the containing app and keyboard extension.
  - Also includes the keyboard's typing languages in space-bar order and the letter layout chosen for each, written by the containing app.
  - Also includes the keyboard toolbar's layout key, written by the containing app and read by the keyboard extension, the local modified date iCloud sync keeps for it, the app-local flag for the Toolbar screen's first removal, and the app-local list of toolbar buttons this device has shown as new.
  - Also includes the shared page look keys (text size, theme, font, line spacing) and the Speak reader's dock visibility key that `PageLookStore` saves to (keeping their `KeyVox.App.SpeakReader…` stored names), and the local modified dates iCloud sync keeps for them.
  - Also includes the shared keyboard typing settings (auto-capitalization, auto-correction, shift caps lock, predictive text, emoji keyboard, period shortcut, and Open on 123), the typing-memory reset generation, the keyboard's emoji Frequently Used and per-emoji skin-tone keys, and the app-owned review-request dates and last requested version.
- `KeyVox iOS/App/iCloud/AppSettingsStore.swift`
  - Owns the device-local active dictation provider and Whisper language selection alongside the app's other persisted settings.
  - Its static resolvers read the saved provider, Whisper language, Paragraphs, and Lists values from defaults; the store and the Transcription AU extension both use them.
  - Validates restored Whisper language identifiers against `WhisperBaseLanguageCatalog` and defaults missing or unsupported values to Auto Detect; this preference is intentionally not part of iCloud settings sync.
  - Owns the user-facing Compact Keys availability toggle, which defaults on and clears any active compact mode when disabled.
  - Owns the Split Keyboard toggle, which defaults on and, when turned back on, saves the keyboard as split again.
  - Owns the published keyboard typing settings shown on the Keyboard settings screen; every toggle defaults on except Open on 123, which defaults off, and each writes its shared App Group key for the keyboard extension to read.
  - Owns the keyboard theme choice, written to its shared App Group key and resolved through `KeyboardThemeID` so a missing or unknown saved value falls back to the KeyVox theme.
  - Owns the keyboard toolbar's layout (`keyboardToolbarLayout`), written to its shared App Group key as `KeyboardToolbarLayoutStorage` saves it and synced through iCloud.
  - Owns the saved keyboard typing languages, in space-bar order, and the letter layout chosen for each, written to their shared App Group keys as saved; `KeyboardTypingLanguageSelection` resolves what the keyboard uses from them.
  - Owns the dictation timeout, defined by `SessionDisableTiming` with a single shared default of 15 minutes that also supplies `SessionPolicy`'s idle timeout.
- `KeyVox iOS/App/iCloud/PageLookStore.swift`
  - Owns the shared page look (text size, theme, font, and line spacing) and whether the Speak reader's dock shows. Each is published, saved to its existing `KeyVox.App.SpeakReader…` App Group key as it changes, and restored at launch, with a missing or unknown saved value falling back to the default. Only the containing app compiles it, which is why it is not part of `AppSettingsStore`.
- `KeyVox iOS/App/iCloud/PageLookCloudSetting.swift`
  - Names each shared page look preset, and the Speak reader's dock visibility, as iCloud syncs it: its value and modified-date keys in `KeyVoxiCloudKeys`, its local modified-date key, its default, and how its raw value is read from, observed on, and applied to `PageLookStore`, where an unknown raw value becomes the default. `CloudSyncCoordinator` syncs every case through the same helpers its other single settings use.
- `KeyVox iOS/App/iCloud/KeyVoxPlaybackVoice.swift`
  - Dependency-free shared playback-voice catalog used by both `AppSettingsStore` and the share extension when resolving canonical TTS voice IDs and display names.
- `KeyVox iOS/App/Integration/TranscriptionAUContract.swift`
  - The message contract between the keyboard and the Transcription AU extension: channel name, component description, commands, outcomes, and keys; audio goes as an ordered list of capture chunks.
- `KeyVox iOS/App/Integration/SpeakAUContract.swift`
  - The message contract between the app and the Speak AU extension: channel name, component description, commands, preparation states, failures, keys, and the long-poll wait. The extension target compiles it too.
- `KeyVox iOS/App/Integration/SpeakAUFrameCoding.swift`
  - Turns synthesized frames, their chunk compute included, into the property-list values the Speak AU message channel carries, and back. The extension target compiles it too.
- `KeyVox iOS/App/Integration/KeyVoxKeyboardBridge.swift`
  - App-side IPC endpoint for start/stop/cancel/disable-session/style-rewrite commands and extension-facing state publishing.
  - Publishes each ready transcription with its utterance ID and selected style identifier.
  - Refreshes the shared heartbeat only while `KeyboardWarmStartPolicy` allows a warm start, and withdraws it otherwise; recorder-tap heartbeats stay ungated.
  - Keeps the app's in-front mark fresh every second while it is set.
- `KeyVox iOS/App/Integration/KeyboardTypingMemoryLocation.swift`
  - Single source of truth for where each typing language's memory lives in the App Group: English, the language the keyboard typed in before it had languages, keeps the original `Keyboard/typing-memory.json`, and every other language has `Keyboard/typing-memory-<language>.json` beside it. Compiled into the containing app, keyboard extension, and tests.
- `KeyVox iOS/App/KeyboardLanguages/KeyboardTypingLanguageSelection.swift`
  - Resolves the keyboard's typing languages from the saved languages and layouts and the bundled catalog: saved order kept, languages the keyboard does not bundle dropped, a saved layout used only when the language offers it, and, when nothing saved is bundled, the bundled language iOS shows the bundle in, matched from the user's preferred languages, else the language it was written in (`systemFallbackLanguage`), else the first bundled language; the keyboard types in the last language it used while that one is still selected, else the first (`activeLanguage(lastUsed:)`); a swipe across the space bar switches languages only with more than one selected (`switchesLanguages`), which the keyboard and the Languages settings' switch note both follow. Compiled into the containing app, the keyboard extension, and tests.
- `KeyVox iOS/App/KeyboardLanguages/AppSettingsStore+KeyboardTypingLanguages.swift`
  - The containing app's resolved typing languages and layouts (`keyboardTypingLanguageSelection`): the saved languages and layouts resolved against the bundled catalog, for every settings view that shows them.
- `KeyVox iOS/App/KeyboardLanguages/KeyboardBundledTypingLanguages.swift`
  - The containing app's copy of the keyboard's typing-language catalog, read from the typing package's resource bundle inside the keyboard extension, since the app does not bundle the typing data.
- `KeyVox iOS/App/KeyboardLanguages/KeyboardTypingLanguageName.swift`
  - A typing language's name from `Locale` in the language the app shows, with its region in parentheses for a regional variant, and the short code the space bar shows, with its region only when another selected language shares the code and the region is a single country.
- `KeyVox iOS/App/KeyboardLanguages/KeyboardLetterLayoutName.swift`
  - The name a letter layout is shown by: the name the system's own Keyboard settings show for it (the iOS 27.2 Settings app's `KeyboardLayouts` strings), localized through the app's string catalog, or the layout's identifier when no name is written for it.
- `KeyVox iOS/App/Integration/KeyboardWarmStartPolicy.swift`
  - Decides whether the keyboard may start dictation without opening the app: the app is active, a dictation session, in-progress dictation, or TTS is active, or Live Activities are off.
- `KeyVox iOS/App/Integration/KeyboardTypingMemoryReset.swift`
  - App-side reset of what the keyboard learned from typing, in every language or one: increments the shared reset generation, or the language's count in the per-language generations, before removing every language's file or that language's, so a keyboard still holding the old memory never saves it again.
- `KeyVox iOS/App/Integration/KeyboardTypingMemoryResetScope.swift`
  - Which memory a Keyboard settings reset forgets: every language's as the only reset while the keyboard has one language, every language's picked among several, or one language's.
- `KeyVox iOS/App/LiveActivity/KeyVoxSessionLiveActivityCoordinator.swift`
  - App-side owner that mirrors session state and weekly-word count into the widget extension through ActivityKit.
  - Prepares the required Live Activity before background audio-recording intents start and reconciles the pending activity against the actual session outcome.
  - Keeps an activity started for a successful audio-recording intent showing until the session ends, even if the Live Activities setting is turned off mid-session.
  - Exposes whether a Live Activity is actually showing; dismissed or ended activities do not count, and a removed cached activity is replaced by another showing one or a new request.
  - Ends every showing Live Activity during app termination, waiting briefly because the process exits when termination handling returns.
- `KeyVox iOS/App/LiveActivity/KeyVoxSessionLiveActivityAttributes.swift`
  - Shared ActivityKit attributes and content state.
- `KeyVox Widget/AppIntent.swift`
  - `EndSessionIntent` that posts the shared disable-session Darwin notification.
- `KeyVox Widget/KeyVox_WidgetLiveActivity.swift`
  - Lock screen and Dynamic Island UI for the live activity.

### Model Installation and Recovery

- `KeyVox iOS/Core/Downloads/ResumableDownloadTransport.swift`
  - Reusable transport owner for paired foreground and background `URLSession` instances, synchronized per-family session creation, task discovery and deduplication, pending resume data, cancellation, and background-session completion handlers.
  - Contains no model catalog, installation path, retry policy, persisted job, or finalization logic. Each model family supplies those policies through `ResumableDownloadTransportDelegate`.
- `KeyVox iOS/Core/Downloads/ResumableDownloadTransport+Lifecycle.swift`
  - Owns the reusable foreground/background handoff state machine.
  - Cancels tasks with resume data, transfers the resume tokens to the destination session through the family delegate, and follows a newer lifecycle state if the app changes phase while a handoff is running.
- `KeyVox iOS/Core/Downloads/ResumableDownloadTransport+SessionDelegate.swift`
  - Converts raw `URLSessionDownloadDelegate` callbacks into family-neutral progress, temporary-file completion, task completion, and background-event notifications.
- `KeyVox iOS/Core/Downloads/ResumableDownloadTaskDescriptor.swift`
  - Encodes and decodes the universal `jobID` plus `artifactID` identity stored in `URLSessionTask.taskDescription`.
  - Family separation comes from distinct transport instances and background-session identifiers, allowing independent download families to run simultaneously without sharing or cancelling each other's tasks.
  - The transport is reusable because model-specific persistence, installation, scheduling, and retry behavior stay behind its delegate boundary.

- `KeyVox iOS/Core/ModelDownloader/ModelManager.swift`
  - Observable owner of per-model install state, active-install gating, user-facing download/delete/repair actions, relaunch recovery, and Dictation transport lifecycle handoffs.
  - Enforces one active download/install at a time and keeps provider selection persistence outside the model manager.
- `KeyVox iOS/Core/ModelDownloader/DictationModelCatalog.swift`
  - iOS-local model descriptor catalog for `Whisper Base` and `Parakeet TDT v3`, including artifact metadata and rooted install layout rules.
- `KeyVox iOS/Core/ModelDownloader/InstalledDictationModelLocator.swift`
  - Rooted install/staging locator plus legacy Whisper migration and lightweight installed-model resolution helpers for Whisper and Parakeet.
- `KeyVox iOS/Core/ModelDownloader/ModelBackgroundDownloadCoordinator.swift`
  - Dictation-specific owner of the reusable foreground/background transport and the existing `com.cueit.keyvox.model-download.background-session` namespace.
  - Reconciles the persisted Dictation job with both sessions, prepares staged artifact downloads, and limits cancellation and recovery to the active Dictation job.
- `KeyVox iOS/Core/ModelDownloader/ModelBackgroundDownloadCoordinator+Transport.swift`
  - Recreates every unfinished Dictation artifact in the destination session during foreground/background handoff.
- `KeyVox iOS/Core/ModelDownloader/ModelBackgroundDownloadCoordinator+TransportDelegate.swift`
  - Maps transport callbacks into Dictation artifact state, rejects non-2xx responses, and moves successful temporary downloads into the existing model staging location.
- `KeyVox iOS/Core/ModelDownloader/ModelBackgroundDownloadCoordinator+State.swift`
  - Serializes persisted Dictation job mutations, preserves monotonic per-artifact progress, and publishes state changes.
- `KeyVox iOS/Core/ModelDownloader/ModelBackgroundDownloadJob.swift`
  - Durable representation of the Dictation job UUID, per-model and per-artifact transfer state, monotonic aggregate progress floor, and finalization state.
- `KeyVox iOS/Core/ModelDownloader/ModelBackgroundDownloadJobStore.swift`
  - Persistence seam for the active Dictation job at `Models/model-download-job.json`.
- `KeyVox iOS/Core/ModelDownloader/ModelManager+InstallLifecycle.swift`
  - Finalization, extraction, manifest writes, staged-file cleanup, model-specific preload sequencing (both Whisper and Parakeet installs finish with the model loaded), and safe delete/repair coordination after downloads complete.
- `KeyVox iOS/Core/ModelDownloader/ModelManager+Validation.swift`
  - Strict readiness validation for rooted installed artifacts and install manifests.
- `KeyVox iOS/Core/ModelDownloader/ModelDownloadBackgroundTasks.swift`
  - App-side background repair task registration and scheduling.
- `KeyVox iOS/Views/Components/ModelUpdatePrompt.swift`
  - Presentation owner for the Parakeet artifact-update prompt, including Download/Later actions and modal accessibility focus.
  - The prompt does not decide model currency or perform downloads; its caller supplies the pending update state and actions.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteModelCatalog.swift`
  - App-local catalog for the Vibes rewrite base model and package-provided bundled adapter filenames.
  - Current base model is `Qwen2.5-0.5B-Instruct` from `Qwen/Qwen2.5-0.5B-Instruct-GGUF`, artifact `qwen2.5-0.5b-instruct-q4_k_m.gguf`, with strict SHA-256 validation and a 491,400,032-byte expected size.
  - Current bundled adapters are provided by `KeyVoxVibesAdapters`: `polished-alpha-028-lora.gguf` and `casual-alpha-9-lora.gguf`.
- `KeyVox iOS/Core/LocalRewriteModel/InstalledLocalRewriteModelLocator.swift`
  - Finds the installed Vibes base model, its manifest, and the LoRA adapters, bundled first and installed as the fallback; used by `LocalRewriteModelManager` and the Transcription AU extension.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteModelManager.swift`
  - Containing-app owner for local Vibes model install state, lifecycle recovery, foreground-owned finalization, manifest validation, SHA-256 integrity checks, delete/repair-style cleanup, and adapter URL resolution.
  - Resolves LoRA adapters from the bundled `KeyVoxVibesAdapters` package first and falls back to the installed model directory only when needed.
  - Invalidates the local inference service when the installed base model is deleted or replaced.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteModelManager+BackgroundLifecycle.swift`
  - Starts or resumes the persisted Vibes job, serializes activation recovery, maps job progress into public install state, and finalizes completed downloads only while the app is active.
  - Builds the artifact and manifest completely in the existing staging directory before replacing the installed model directory.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteBackgroundDownloadJob.swift`
  - Persisted single-artifact Vibes job containing download identity, byte progress, task identity, errors, and finalization state.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteBackgroundDownloadJobStore.swift`
  - Atomic JSON persistence seam for the active Vibes job at `Models/rewrite/background-download-job.json`.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteBackgroundDownloadCoordinator.swift`
  - Vibes-specific owner of the reusable foreground/background transport and the unique `com.cueit.keyvox.vibes-download.background-session` namespace.
  - Reconciles persisted state with both sessions, prevents progress regression across handoffs, and limits cancellation and recovery to the active Vibes job.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteBackgroundDownloadCoordinator+Transport.swift`
  - Recreates the active Vibes transfer in the destination session during a foreground/background handoff.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteBackgroundDownloadCoordinator+TransportDelegate.swift`
  - Maps transport callbacks into Vibes state, rejects non-2xx responses, and moves successful temporary downloads into the existing Vibes staging location.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteBackgroundDownloadCoordinator+DownloadState.swift`
  - Owns persisted Vibes progress and failure mutations plus state-change publication.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteModelInstallManifest.swift`
  - Durable manifest for the installed local rewrite model identity, source repository, artifact filename, expected hash, installed hash, file size, and install date.
- `KeyVox iOS/Core/LocalRewriteModel/LocalRewriteModelInstallState.swift`
  - User-facing install state for not-installed, downloading, installing, ready, and failed local Vibes model states.

### Copied Text Playback and PocketTTS

- `KeyVox iOS/Core/TTS/PocketTTSModelCatalog.swift`
  - Speak download descriptors: the shared engine's files from `KeyVoxTTS.PocketTTSModelSource`, and each voice's prompt file from `PocketTTSModelSource` or, for voices KeyVox makes itself, `KeyVoxTTS.KeyVoxVoiceSource`, installed under the host's layout, plus each voice prompt's SHA-256 value and size, which is also the download size shown for that voice, and the repository each install records.
- `KeyVox iOS/Core/TTS/PocketTTSModelManager.swift`
  - Observable owner of shared PocketTTS Core ML install state and independent per-voice install state.
  - Keeps the public install-state surface, readiness queries, lifecycle bridge to the reusable transport, and queue state for the follow-up voice install flow.
- `KeyVox iOS/Core/TTS/PocketTTSModelManager+BackgroundLifecycle.swift`
  - Creates or resumes persisted Speak download jobs, maps their progress into public install state, performs foreground-owned finalization, and starts the queued voice only after a combined Home engine-plus-voice request finishes installing the shared engine.
- `KeyVox iOS/Core/TTS/PocketTTSModelManager+InstallLifecycle.swift`
  - Public install, repair, and delete entry points for PocketTTS runtime and voice assets. Deleting the shared runtime removes the whole install root with every voice; repairing it clears only the runtime's own files and manifest before downloading again, so installed voices stay.
- `KeyVox iOS/Core/TTS/PocketTTSModelManager+RemovedVoices.swift`
  - Deletes the installed files of voices the app no longer offers when the manager starts.
- `KeyVox iOS/Core/TTS/PocketTTSModelManager+Support.swift`
  - Shared staging, manifest, filesystem replacement, and install-helper utilities used by the PocketTTS manager lifecycle split.
- `KeyVox iOS/Core/TTS/PocketTTSBackgroundDownloadJob.swift`
  - Persisted Speak job model containing the install target, dynamic artifact identity, per-artifact byte progress, retry timing, finalization state, and optional voice queued after a shared-engine install.
- `KeyVox iOS/Core/TTS/PocketTTSBackgroundDownloadJobStore.swift`
  - Atomic JSON persistence seam for the active Speak job at the existing rooted PocketTTS install location.
- `KeyVox iOS/Core/TTS/PocketTTSBackgroundDownloadCoordinator.swift`
  - Speak-specific download owner built on `ResumableDownloadTransport`.
  - Reconciles persisted artifact state with both sessions, prepares zero-byte and remote artifacts, preserves monotonic byte progress across handoffs, and keeps foreground downloads sequential while allowing the background session to own the full remaining job.
- `KeyVox iOS/Core/TTS/PocketTTSBackgroundDownloadCoordinator+Transport.swift`
  - Adapts a transport handoff back into the active Speak job, selecting the existing Speak scheduling policy for the destination session.
- `KeyVox iOS/Core/TTS/PocketTTSBackgroundDownloadCoordinator+TransportDelegate.swift`
  - Handles family-neutral transport callbacks at the Speak boundary, moves completed temporary files into Speak staging, validates HTTP responses, and dispatches completion into Speak scheduling or retry behavior.
- `KeyVox iOS/Core/TTS/PocketTTSBackgroundDownloadCoordinator+DownloadState.swift`
  - Owns persisted Speak artifact progress, completion, and failure mutations plus state-change publication.
- `KeyVox iOS/Core/TTS/PocketTTSBackgroundDownloadCoordinator+Scheduling.swift`
  - Advances the next sequential foreground Speak artifact after a successful foreground task completes.
- `KeyVox iOS/Core/TTS/PocketTTSBackgroundDownloadCoordinator+RateLimit.swift`
  - Owns Speak HTTP 429 parsing, persisted retry timing, and background retry task creation.
- `KeyVox iOS/Core/TTS/PocketTTSEngine.swift`
  - App-owned streaming TTS engine wrapper around a `PocketTTSEngineRuntime` it makes for the installed assets, and remakes when they change.
  - Owns the app-side runtime factory and shared linguistic-analyzer injection seams, explicit prepare/unload lifecycle, the prewarm outside the app, prepared-runtime compute-mode guards, and debug load/unload visibility.
  - Preparing for a request lets go of a runtime that fell back during an earlier one, so the next request starts on a new runtime.
- `KeyVox iOS/Core/TTS/TTSEngine.swift`
  - The engine protocol `TTSManager` plays through, including whether the synthesis keeps speed in the background, the prewarm outside the app, and the background speed loss callback on an audio stream.
- `KeyVox iOS/Core/TTS/PocketTTSEngineRuntime.swift`
  - The runtime protocol behind `PocketTTSEngine`: preparation, prewarm outside the app, compute-mode requests, whether the synthesis keeps speed in the background, whether the runtime has fallen back, and streaming from a starting chunk with the background speed loss callback.
- `KeyVox iOS/Core/TTS/InProcessPocketTTSEngineRuntime.swift`
  - Runs `KeyVoxPocketTTSRuntime` in the app's own process, with the CPU-only model set for the background; never keeps speed in the background and loads nothing for a prewarm outside the app.
- `KeyVox iOS/Core/TTS/SpeakAU/SpeakAUConnection.swift`
  - The app's connection to the Speak AU extension's process: connect, send, and disconnect, plus the send for messages a new process answers the same as a running one, which connects again and sends once more when the connected process is gone.
- `KeyVox iOS/Core/TTS/SpeakAU/SpeakAUClient.swift`
  - The `SpeakAUConnection` the app uses. Hosts the Speak AU extension out of process and exchanges `SpeakAUContract` messages with it; every call waits for the answer, calls from several threads at once are safe, and a gone process drops the connection so the next connect starts the extension again.
- `KeyVox iOS/Core/TTS/SpeakAU/SpeakAUPocketTTSRuntime.swift`
  - The runtime over the Speak AU extension: prepares it, with a voice also warming it up, sends each request with its own ID, starts the extension again when a preparation or a new request finds its process gone, and long-polls its frames, cancelling the request in the extension when the stream is cancelled; has the extension free its models when released. Compute-mode requests change nothing, since the extension loads only the GPU model set.
- `KeyVox iOS/Core/TTS/SpeakAU/SpeakAUStreamCancellation.swift`
  - Marks that the app stopped reading a request's frames, read and set from different threads.
- `KeyVox iOS/Core/TTS/SpeakAU/SpeakAUError.swift`
  - Why the Speak AU extension could not prepare or synthesize; the app falls back on any of them and shows none.
- `KeyVox iOS/Core/TTS/SpeakAU/FallbackPocketTTSEngineRuntime.swift`
  - Synthesizes in the Speak AU extension and falls back to the app's own runtime when the extension cannot start, prepare, or start a request, or a request's stream fails partway.
  - Resumes a request cut off partway from the first chunk it had not finished, leaving out as much of that chunk's audio as already went out; ends a request cut off after every chunk finished; reports the background speed loss before any later audio and runs the rest in the compute mode that returns.
  - The request's stream holds the runtime until it ends; once fallen back, the runtime stays on the app's runtime and reports it, so the engine replaces it for the next request; only the extension is prewarmed.
- `KeyVox Speak AU/App/SpeakAUViewController.swift`
  - The Speak AU extension's entry point and Audio Unit factory; shows no interface.
- `KeyVox Speak AU/App/SpeakAU.swift`
  - An Audio Unit that renders no audio and exists for its message channel.
- `KeyVox Speak AU/Core/SpeakAUMessageChannel.swift`
  - Turns the app's messages into synthesis service calls on the message channel's own threads and answers with their results, encoding frames with `SpeakAUFrameCoding`.
- `KeyVox Speak AU/Core/SpeakAUSynthesisService.swift`
  - Owns the extension's PocketTTS runtime, loaded with the GPU model set only and made again when the engine folder changes; prepares and warms up the voice, runs one request at a time from its starting chunk, keeps its frames until the app polls for them, and lets the request go once a poll reports it done.
  - Frees the models on `unload`, and under memory pressure only when no preparation is running and no request is still waiting to be read to its end.
- `Packages/KeyVoxTTS/Sources/KeyVoxTTS/PocketTTSModelSource.swift`
  - Shared source of truth for where the engine comes from: the repository and revision, the engine and voice encoder files with their SHA-256 values and sizes (`PocketTTSModelFile.swift`), the voice prompt frame format and the longest voice prompt the engine accepts, and download URLs. `PocketTTSModelCatalog` installs from it, and `Tools/KeyVoxVoiceCreation` makes new voices with its encoder.
- `Packages/KeyVoxTTS/Sources/KeyVoxTTS/KeyVoxVoiceSource.swift`
  - Shared source of truth for where the voices KeyVox makes itself come from: the `keyvox/speak-voices` repository, its revision, the voice prompt directory, and download URLs. `PocketTTSModelCatalog` installs those voices from it.
- `Packages/KeyVoxTTS/Sources/KeyVoxTTS/HuggingFaceFileURL.swift`
  - Builds the download URL of one file in a Hugging Face repository at one revision for both model sources.
- `Packages/KeyVoxTTS/Sources/KeyVoxTTS/PocketTTSModelMetadata.swift`
  - Declares the installed synthesis model's linguistic language capability. The current model is English-only and does not consume the dictation-language preference.
- `KeyVox iOS/Core/TTS/TTSPlaybackCoordinator/`
  - Split playback transport owner for deterministic startup runway, background-safe continuation, replay capture, pause and resume, metering, progress publishing, playback scheduling, and preserved-TTS route-family selection.
  - `TTSPlaybackCoordinator+ComputeRunway.swift` owns the start of playback for a synthesis that keeps the GPU in the background: `TTSSynthesisComputeMeter.swift` measures the request's compute costs (`TTSSynthesisComputeCosts.swift`) from the `KeyVoxTTSChunkCompute` its frames report, and `TTSComputeRunwayPolicy.swift` turns those costs into the audio playback has to hold before it starts. `TTSPlaybackCoordinator+BackgroundSpeedLoss.swift` moves playback onto the in-app rules when such a synthesis falls back partway. `TTSPlaybackCoordinatorBufferingPolicy.swift` stays the owner of the in-app synthesis rules.
  - `TTSPlaybackCoordinator+LiveSeek.swift` seeks live playback of a synthesis that keeps the GPU in the background: running playback hands over to the kept samples at the new sample without stopping the player node, a paused playback restarts the player node from them, and later frames keep being scheduled after them. `TTSLiveSeekPolicy.swift` decides how far a seek may go (back anywhere generated, forward to the generated audio less the lead playback started on, or the longest wait at the current pace once the synthesis has slowed past it), `TTSLiveSeekPaceMeter.swift` measures the synthesis's pace batch by batch and `TTSPlaybackCoordinator+LiveSeekPace.swift` turns it into that wait, and `TTSLiveSeekTimeline.swift` carries where live playback stands to the Home bar.
  - `TTSPlaybackCoordinator+ReplaySeek.swift` seeks replay: running replay hands over to the audio at the new sample without stopping the player node, and replay that is not running starts over from the sample through `replayLastPlayback`.
  - `TTSSeekTransition.swift`, `TTSSeekHandover.swift`, and `TTSPlaybackCoordinator+SeekTransition.swift` keep a seek from cutting the waveform and clicking: the audio at the new spot takes over from the audio that was playing at one exact sample of the player node's clock, a short lead ahead, through a short crossfade built from the audio that plays at that sample. `TTSSeekHandover.swift` holds that sample and places every later buffer on the player node's clock after it; `TTSSeekTransition.swift` holds the crossfade and the lead. With nothing playing, the new spot fades in from silence.
  - `TTSPlaybackCoordinator+FadeOut.swift` keeps a pause and a stop from cutting the waveform: a short fade of the audio that plays a lead ahead takes over from everything the player node holds, at one exact sample of its clock, and the player node and engine halt only once the output has played the fade. A pause holds the sample the fade began at and resumes from it with a fade-in; a stop is stopped at once and only its halt waits for the fade.
  - `TTSPlaybackCoordinator+Loudness.swift` reads how loud the voice is where playback stands, on request, from the samples playback already keeps and the position it already tracks; `TTSPlaybackLoudness.swift` turns the 80 milliseconds ending there into a level from 0 to 1. Nothing is added to the audio engine, and it reads 0 while playback is paused, fading out, or not running.
  - `TTSPlaybackCoordinator+AudioSessionActivation.swift` owns playback session activation and deactivation, using the asynchronous calls of the session (`activateAsynchronously`, `deactivateAsynchronously`) where it reports `activatesAsynchronously`, as `AVAudioSession` does on iOS releases that provide them, and synchronous activation otherwise.
  - `TTSPlaybackCoordinator+AudioSessionOrder.swift` runs audio session operations one at a time in the order they were asked for, so an activation or deactivation from an earlier playback never lands on a newer one. Where the session activates asynchronously, `TTSPlaybackCoordinator+Lifecycle.swift` queues each setup there (`configureAudioSession(for:)`, which leaves the session alone for a playback called off before its turn), each asynchronous deactivation, and the paused hand-off.
- `KeyVox iOS/Core/TTS/TTSManager/`
  - Split high-level copied-text playback owner for request lifecycle, preparation progress, replay state, live seek routing and its published timeline, paused replay restoration, lifecycle observation, system playback command routing, App Group TTS state publishing, and the consume-on-success free-speak hook used by phase-one monetization.
  - Owns user-configured Speak Timeout behavior by unloading the PocketTTS runtime immediately, after the selected warm-retention window, or never after playback or a prewarm has loaded the runtime; paused playback whose audio is all generated starts the same timeout, and playback running again cancels it.
  - `TTSManager+Prewarm.swift` prewarms the Speak AU extension with the selected voice when the app becomes active, except under the `Immediately` timeout, loads nothing in the app when the extension cannot prepare, and releases an unused prewarm on the Speak Timeout.
  - `TTSManager+BackgroundSpeedLoss.swift` handles a synthesis that falls back partway to the app's runtime: playback follows the in-app rules from there, and already in the background, started playback that is not background safe pauses and playback that has not started waits for the app; it returns the compute mode the rest of the request runs in.
  - Honors the development-only force-regeneration flag so matching copied text can regenerate instead of reusing the replay cache during debugging.
  - `TTSManager+Loudness.swift` passes on the playback coordinator's loudness reading for views that move with the voice, which read it only while they are on screen.
  - `TTSManager+AudioSharing.swift` says whether the Speak on show has all of its audio rendered and saved, by `TTSManagerPolicy.canShareSavedPlayback`, and hands that audio out as a `TTSShareableAudio`. While a new Speak is still being generated, the audio saved from the one before it is not shareable.
- `KeyVox iOS/Core/TTS/TTSSystemPlaybackController.swift`
  - Public `MediaPlayer` integration owner for lock screen and Control Center now-playing metadata, replay scrubber command exposure, and remote transport command wiring.
- `KeyVox iOS/Core/TTS/TTSReplayCache.swift`
  - Persistence layer for the last replayable rendered playback and paused replay sample offsets.
- `KeyVox iOS/Core/TTS/TTSShareableAudio.swift`
  - The audio of a saved Speak, all of it rendered: one channel of samples and their rate, with the voice's name and the time the Speak was made, which its file is named after.
- `KeyVox iOS/Core/TTS/TTSShareableAudioFile.swift`
  - Makes the file a saved Speak is shared as: an M4A at the AAC encoder's highest bit rate for one channel at Speak's sample rate. The file is named after the brand, the voice as the person sees it, and the time the Speak was made, written the same way in every language and region. There is one file, in the temporary directory, and each share replaces it; a write that fails leaves no file behind.
- `KeyVox iOS/Core/TTS/TTSPreviewPlayer.swift`
  - Shared bundled-preview playback owner used by both the KeyVox Speak settings screen's voice previews and the KeyVox Speak intro demo.
- `KeyVox iOS/Core/TTS/AudioModeCoordinator.swift`
  - Single arbitration surface for dictation-versus-TTS transitions, including pause/resume/replay transport.
  - Also enforces the copied-text playback entitlement gate for every new TTS start path before playback begins.
  - Selects the Home tab when Speak starts, except when the Speak Anywhere action starts it, with or without text, while a Speak Anywhere setup is on screen, so the person stays in the setup.
- `KeyVox iOS/App/Shortcuts/SpeakAnywhereSetupPresence.swift`
  - Counts the Speak Anywhere setups on screen: the steps opened from Speak settings and a Speak sheet that includes them, each marked by `showsSpeakAnywhereSetup` (`Views/SpeakAnywhereSetup/SpeakAnywhereSetupPresenceModifier.swift`).
- `KeyVox iOS/Views/HomeTabView/TTS/HomeTabView+TTSPresentation.swift`
  - Defines `TTSPreparationPresentationPolicy`, the pure spinner/progress visibility policy tested separately from Home view copy and layout.

### KeyVox Vibes and Style Rewrite

- `Packages/KeyVoxStyleRewrite/`
  - Shared style-transform package used by the iOS app.
  - Owns language-aware `TextTransformRequest`, `TextTransformResult`, chunk timings, typed error summaries, language-preserving latest-utterance artifact models, style configuration, token-aware chunk planning, model-response orchestration, fallback/error policy, prompt-leak fallback, output repair, and deterministic Chill formatting.
  - Keeps the package name generic (`KeyVoxStyleRewrite`) while the iOS app presents the feature as `KeyVox Vibes`.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/StyleRewriteDictationConfiguration.swift`
  - Defines the persisted style enum and request construction.
  - Current style order is `None`, `Casual`, `Polished`, `Chill`.
  - `None` produces no transform request.
  - `Casual` uses the casual LoRA prompt for light cleanup, preserving slang, profanity, grammar, meaning, lists, paragraph breaks, and the word `like`, while formatting clear numbers, dates, money, and percentages.
  - `Polished` uses the polished LoRA prompt for a medium readability pass that removes spoken filler and false starts, standardizes `ain't`, preserves meaning/structure/paragraph breaks, and uses numerals where appropriate.
  - `Chill` uses the casual LoRA prompt for cleanup, then applies deterministic lowercase/limited-punctuation formatting through `ChillHeuristicFormatter`.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/TextTransformChunkPlanner.swift`
  - Plans chunks before model calls using a budget of instructions, prompt wrapper, input chunk, expected output expansion, and safety margin within the configured context window.
  - Prefers semantic boundaries, then falls back to word-level splits when one segment is too large.
  - Uses a conservative approximate counter through `StyleRewriteTextTransformTokenCounter`.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/StyleRewriteTextTransformer.swift`
  - Generic chunk-runner-backed transformer used by the app and keyboard IPC client.
  - Applies the model response, style-specific processing modes, Casual cleanup metadata, deterministic output repair, prompt-leak fallback, and Chill cleanup-plus-heuristic path.
  - Falls back to the post-processed base text when the local model is unavailable, prompt input is too long, generation fails, prompt output leaks instructions, or otherwise requires full fallback.
  - For chunk-level errors that do not require full fallback, keeps the failed chunk as base text and records chunk errors.
  - Passes the request language into shared linguistic output repair so native or portable evidence is selected by the composed analyzer rather than inferred from the text.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/StyleRewritePromptLeakGuard.swift`
  - Detects significant instruction/prompt leakage in generated output and converts it into a base-text fallback with a typed prompt-leak error summary.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/OutputRepair/`
  - Runs deterministic post-model repair after local rewrite output and before app injection.
  - `RepairTokenization.swift` maps word tokens to roles and lemmas through the injected shared linguistic analyzer rather than constructing a separate system tagger.
  - `PunctuationRepair.swift` preserves punctuation facts before more specific fact repairs.
  - `TerminalPunctuationBoundaryRepair.swift` preserves source-backed terminal `!` and `?!` boundaries across model rewrites and Chill heuristic formatting.
  - `AddressFactRepair.swift` preserves source-backed address facts before money and number repair.
  - `NumberEvidence.swift` is the shared source of truth for factual number evidence used by general number repair and money repair.
  - `NumberEvidenceRepair.swift` coordinates factual number preservation, including separator evidence repair, changed number repair, and deleted number repair.
  - `NumberSeparatorEvidenceRepair.swift` preserves factual numeric separators, including decimal-vs-time evidence such as `5.30` versus `5:30`, while rejecting ambiguous date-detector output split into whitespace-separated adjacent detections.
  - `MoneyFactRepair.swift` owns currency-specific repair while using shared number evidence for amount values and resolving currency units from lemma evidence or the token surface.
  - `APStyleNumberRepair.swift` owns AP-style number presentation only, after factual number evidence has been repaired.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/ChillHeuristicFormatter.swift`
  - Deterministic Chill formatter after optional local-model cleanup.
  - Lowercases, removes unsupported punctuation, preserves emoji, symbol characters, and email-shaped inline tokens, keeps question marks where sentence boundaries require them, separates interior sentence boundaries with periods, and leaves the final cluster without a trailing period unless it is a question.
- `Packages/KeyVoxLocalInference/Sources/KeyVoxLocalInference/LocalLanguageModel.swift`
  - Public local language model request, result, configuration, error, and generation protocol types.
  - Implementation lives in the `LlamaLocalLanguageModel*.swift` files.
  - Owns model/context creation, adapter attachment, quiet llama logging, prompt formatting through the model chat template, tokenization, prompt-too-long checks, greedy decoding, cancellation, cache clearing, unload, and generation metrics.
- `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/KeyVoxVibesAdapterCatalog.swift`
  - Typed catalog for bundled KeyVox Vibes LoRA adapters.
  - Exposes adapter IDs, filenames, compatible base-model ID, and `Bundle.module` resource URL lookup for Polished and Casual.
- `KeyVox iOS/Core/StyleRewrite/LocalRewriteInferenceService.swift`
  - App-owned local inference cache for the installed Vibes base model plus the currently requested LoRA adapter.
  - Provides the cached `LlamaLocalLanguageModel` for polished, casual, chill, or no adapter and unloads when the local rewrite model is invalidated or the utterance-scoped rewrite lifecycle is released.
- `KeyVox iOS/Core/StyleRewrite/LocalStyleRewriteTextTransformer.swift`
  - iOS adapter from `KeyVoxStyleRewrite` chunk requests into `KeyVoxLocalInference`.
  - Receives the app's shared linguistic analyzer, maps Polished to `polished-alpha-028`, maps Casual and Chill to `casual-alpha-9`, prewarms the selected model/adapter without generating text, cancels pending prewarm work when resources are released, sends short LoRA prompts, unloads the local rewrite inference cache on release, and logs local inference load/prefill/decode/total timing in debug builds.
- `KeyVox iOS/Core/StyleRewrite/StyleRewritePipelineCoordinator.swift`
  - iOS app-side adapter between `TranscriptionManager` / `DictationPipeline` and `KeyVoxStyleRewrite`.
  - Resolves the current `AppSettingsStore` style, carries the pipeline or IPC language into transform requests, forwards utterance-scoped prewarm/release calls to the app-owned local transformer, converts package results into `DictationPipelineTextProcessingResult`, records latest-utterance artifacts, and answers keyboard restyle requests, which both the app's IPC handler and the Transcription AU extension use.
- `KeyVox iOS/Core/StyleRewrite/StyleRewriteLatestArtifactStore.swift`
  - App Group latest-artifact persistence for the most recent dictation.
  - Stores the utterance ID and provider-reported language with raw provider text, post-processed base text, selected inserted text, selected pre-Caps text, selected style identifier, deterministic paragraph/list variants, variant timing/error metadata, inference duration, transform duration, and creation date.
  - Exposes raw `Data` and decoded artifact access for keyboard Vibes revert/restyle flows.
- `KeyVox iOS/Views/StyleTabView+KeyVoxVibes.swift`
  - Branded KeyVox Vibes section inside the existing Style tab.
  - Uses the same app-card treatment as nearby settings surfaces while keeping the broader tab named `Style`.

### Audio and Transcription Runtime

- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationPipeline.swift`
  - Owns the transcribe, post-process, optional transform, and insertion boundary and carries the provider-reported language into text-processing context and the final result.
  - Accepts a caller-supplied utterance ID and, when an output delivery handler is configured, delivers `DictationPipelineOutputDelivery` values carrying that ID, the output text, and the selected style identifier instead of calling the paste closure.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/TranscriptionPostProcessor.swift`
  - Owns ordered transcription normalization and uses the analyzer injected by the containing app for dictionary and numeric linguistic evidence.
  - Removes model-generated literal ellipsis artifacts as its last step before the all-caps override, keeping spoken ellipses and repairing word spacing.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/AudioParagraphChunker.swift`
  - Splits long captures into decode chunks and, when providers pass shared VAD speech segments, prefers fallback boundaries in VAD-confirmed gaps so active speech is not split.
- `KeyVox iOS/Core/Audio/AudioRecorder.swift`
  - Public recorder and monitoring surface.
  - Tracks session warmth, meter state, and last capture facts.
- `KeyVox iOS/Core/Audio/AudioRecorder+Session.swift`
  - Owns `AVAudioSession` configuration, warm-engine setup, route-recovery retries, interruption observation, and monitoring lifecycle.
- `KeyVox iOS/Core/Audio/AudioRecorder+AudioSessionActivation.swift`
  - Owns the recorder's session category configuration plus activation and deactivation, using the asynchronous system activation calls where the running iOS release provides them and synchronous activation otherwise.
- `KeyVox iOS/Core/Audio/AudioRecorder+Streaming.swift`
  - Owns input-buffer conversion, capture accumulation, and live meter/signal-state updates scaled by live speech probability.
- `KeyVox iOS/Core/Audio/AudioBluetoothRoutePolicy.swift`
  - Shared preserved-TTS Bluetooth route-family policy.
  - Maps the built-in microphone setting to the playback route family without changing the recorder baseline warm-session contract.
- `KeyVox iOS/Core/Audio/AudioRecorder+StopPipeline.swift`
  - Owns stop-time and interruption-time capture finalization.
- `KeyVox iOS/Core/Audio/StoppedCaptureProcessor.swift`
  - Produces cleaned `StoppedCapture` values and rejects silence before inference, for the recorder and the Transcription AU extension.
- `KeyVox iOS/Core/Audio/AudioCaptureTuning.swift`
  - The capture output format, signal thresholds, and normalization values shared by the recorder and the Transcription AU extension.
- `KeyVox iOS/Core/Audio/LiveInputSignalState+IPC.swift`
  - Maps the recorder's live signal state to the shared live-meter signal state.
- `KeyVox Transcription AU/App/TranscriptionAUViewController.swift`
  - The Transcription AU extension's entry point and Audio Unit factory; shows no interface.
- `KeyVox Transcription AU/App/TranscriptionAU.swift`
  - An Audio Unit that renders no audio and exists for its message channel.
- `KeyVox Transcription AU/App/TranscriptionAUServiceRegistry.swift`
  - Composition root for the extension's process: builds the app's dictation services on the shared container, applies the saved dictation settings, rereads the dictionary per dictation, builds the post-processor off the main thread, and unloads the dictation models on request.
- `KeyVox Transcription AU/Core/TranscriptionAUMessageChannel.swift`
  - Turns the keyboard's messages into session and restyle calls on the main thread and answers with their results; a message carrying several capture chunks adds them to the session one by one, in order.
- `KeyVox Transcription AU/Core/TranscriptionAURestyle.swift`
  - Runs the keyboard's restyle of an inserted dictation with the extension's Vibes model while the containing app's session is not running; a new restyle replaces one still running.
- `KeyVox Transcription AU/Core/TranscriptionAUSession.swift`
  - Runs one keyboard dictation: marks the latest transcription as an earlier dictation's without removing it, accumulates the audio with the recorder's accumulator, runs stop-time processing and the shared dictation pipeline in `TranscriptionManager`'s order, records the latest artifact, and publishes the transcript record.
- `KeyVox Transcription AU/Core/TranscriptionAUSelectedVibe.swift`
  - Holds the Vibe the keyboard sent with the current dictation's `begin`, replaced by the one it sends with `finish`.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperService+TranscriptionCore.swift`
  - Runs shared voice-activity analysis before Whisper decoding, rejects captures with no detected speech, skips chunks without speech overlap, and compacts selected speech ranges, keeping short pauses as spoken and joining longer gaps with a bounded, faded slice of the source audio.
  - Falls back to full source chunks and the existing decoder no-speech safeguards when VAD analysis is unavailable.
  - Starts or reuses the in-flight background warmup, waits for it inside the transcription task, and applies the configured language and dictionary hint prompt only after loading finishes.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperService+ModelLifecycle.swift`
  - Loads the VAD detector and then the Whisper model off the main actor in one background warmup, installs the result only when it is still the current warmup, exposes `preloadIfNeeded()` for callers that must finish with the model loaded, and cancels pending warmup on unload.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/SpeechModelLoadQueue.swift`
  - Shared serial queue that runs blocking VAD detector and Whisper model loads one at a time off the main actor.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperSpeechRangePlanner.swift`
  - Converts shared VAD timestamps into padded, bounded frame ranges and compacts those ranges for Whisper decoding.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperSegmentTextAssembler.swift`
  - Assembles each Whisper chunk off the main actor, passing the detected language into conservative continuation-name analysis and casing repair backed by an immutable pronunciation lookup snapshot.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/ParakeetService+TranscriptionCore.swift`
  - Loads the shared VAD analyzer in a background warmup through `SpeechModelLoadQueue`, ends a cancelled request once that load finishes, rejects a whole capture when no speech is detected, and otherwise preserves the original chunk audio for Parakeet decoding.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/ParakeetService+Backend.swift`
  - Adapts the service to the package's backend contract while retaining Core ML as the iOS runtime.
- `Packages/KeyVoxWhisper/Sources/KeyVoxWhisper/`
  - Owns the low-level Whisper context, request parameters and snapshots, segments, language metadata, compute policy, and encoder configuration while consuming the shared speech runtime from `KeyVoxVoiceActivity`.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Audio/SpeechAudioFileLoading.swift`
  - Routes iOS audio-file loading through AVFoundation and returns mono 16 kHz inference samples.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/PlatformNumericTextProtection.swift`
  - Uses Apple's date and address detectors behind the shared numeric-protection boundary so normalization preserves recognized spans.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/SpelledOutNumberParser.swift`
  - Centralizes spelled-number parsing shared by date and math normalization.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/FileTypes/`
  - Loads the packaged `mime-db.json` registry and protects recognized file extensions during sentence capitalization.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Support/KeyVoxCoreResources.swift`
  - Centralizes access to packaged pronunciation and file-type data and the package string catalog through the default SwiftPM bundle, with a one-time host configuration seam.
- `KeyVox iOS/Core/Transcription/DictationService.swift`
  - iOS-local transcription-service abstraction used by the runtime manager.
- `KeyVox iOS/Core/Transcription/TranscriptionManager.swift`
  - Primary iOS runtime state machine and dictation owner.
  - Exposes typed start/stop command results used by keyboard, URL, and App Shortcut entry points; a new recording marks the previously published IPC transcript as an earlier dictation's before capture begins, keeping it as the latest transcription.
  - Passes each utterance ID into `DictationPipeline`, receives output through the pipeline's delivery handler, publishes it only when the delivery matches the active utterance, and publishes the utterance ID and selected style identifier with the transcript; interrupted-capture recovery reuses the recovery ID as its utterance ID.
  - When immediate microphone release is requested, preserves transcription after an initial shutdown failure, retries shutdown after output completes, and restores the configured idle timeout if that retry also fails.
  - Starts loading the dictation model when a recording starts, so it loads while the user speaks.
  - Starts KeyVox Vibes prewarm after audio recording successfully begins, never before recorder startup finishes.
  - Adopts the shared latest transcription when the app becomes active, so a dictation recorded in the keyboard shows as the latest one.
  - Releases the utterance-scoped KeyVox Vibes local rewrite cache after dictation output is published, and on stale, empty, cancelled, or unavailable-model stop paths.
  - Prints speed-profile transformation duration, style, processing mode, chunk count, errors, and raw final text when raw debug logging is enabled.
- `KeyVox iOS/Core/Transcription/TranscriptionManager+SessionLifecycle.swift`
  - Idle shutdown, user-configured session timeout scheduling including Never, deferred disable-session handling, and watchdog cleanup.
  - Unloads the dictation model once the session has ended and nothing is being transcribed.
  - Releases any retained style rewrite prewarm session when an active utterance is cancelled.
- `KeyVox iOS/Core/Transcription/TranscriptionCommandResult.swift`
  - Typed start and stop outcomes shared by non-UI transcription command callers.
- `KeyVox iOS/Core/Transcription/TranscriptionManager+InterruptedCaptureRecovery.swift`
  - Interrupted-capture staging, immediate keyboard delivery of the partial transcript after an audio interruption, and recovery on app reactivation.
- `KeyVox iOS/Core/Transcription/InterruptedCaptureRecoveryStore.swift`
  - Durable storage for interrupted captures that need to be resumed later.
- `KeyVox iOS/Core/Transcription/SessionPolicy.swift`
  - Session safety thresholds and timeout policy; the default idle timeout comes from the dictation timeout's shared default.

### App UI

- `KeyVox iOS/Views/MainTabView.swift`
  - Four-tab container: Home, Dictionary, Style, Settings. The `TabView` is the outermost container, and each tab owns its own `NavigationStack`.
  - Gives each tab root its title, the Home-only `AppToolbarContent`, and the edge-swipe tab navigation areas, and owns unlock-sheet presentation surfaces for KeyVox Speak and KeyVox Vibes monetization flows.
  - Owns the Settings stack path, clearing it when the selected tab leaves Settings and replacing it with the pages an `AppTabRouter` Settings request asks for, and paints the app background behind that stack so pages sliding with rounded corners never show black corners.
  - Owns the app-shell download confirmation overlay for Home and Settings model downloads so tab bar and toolbar controls are covered while confirmation is active.
  - Owns the app-shell deletion overlay for its `MainTabDeletionConfirmation` items. It deletes dictation models or Vibes AI and resets learned words through `KeyboardTypingMemoryReset`.
- `KeyVox iOS/Views/ContainingAppTab.swift`
  - Source of truth for app-tab ordering, titles, and previous/next navigation.
  - `AppTabRouter` also opens the Settings tab at a page stack through `openSettings(path:)`, which `MainTabView` applies to the Settings navigation path.
  - `AppTabRouter` owns whether Scratch is presented (`isScratchPresented`), which Home's full-screen Scratch cover follows, and `openScratch()`, which selects Home and presents Scratch for Home's Scratch button and the `keyvoxios://scratch` route.
- `KeyVox iOS/Views/HomeTabView/`
  - Filesystem-grouped Home feature surface. `HomeTabView` presents Scratch as a full-screen cover through `AppTabRouter`.
  - `HomeTabView.swift` owns the weekly stats card, promotion carousel placement, last transcription card, Home-level state, and debug-only diagnostics; it gives the carousel its height through a `ScrollBottomHold`, so Home stays still at the bottom while the carousel gets shorter.
  - `IOSPromotionCarousel.swift` shows `PromotionCenter.campaigns` one card at a time with page dots that jump to a card, opening on `PromotionCenter.currentCampaign`; a sliding card travels past the screen margin to its edge, each card keeps its own height and the carousel's height follows the cards as they move, measured from its scroll position: a card over the page dots sets it, and a taller card beside them raises it as it nears them and lowers it as it leaves, so no card is cut off and none reaches the dots; the page dots follow the card that fills the carousel, given a height binding it reports its height there and shows the height it is given, and the shown card is kept when campaigns are added or removed, the neighbor gliding into place and the height easing when a card is closed. It shows a single campaign as a plain card.
  - `IOSPromotionCloseAnimation.swift` holds how a closed card leaves and the carousel then settles, shared by the card and the carousel.
  - `IOSPromotionCard.swift` renders one campaign supplied by `PromotionCenter` and performs its button, reporting its use to `PromotionCenter.recordAction(forCampaignID:)` first: a web action opens the page, a screen action goes through `IOSPromotionScreenOpener`. A `dismissible` campaign gets a close button in the card's corner, as on sheets, which eases the card down and fades it out before hiding it through `PromotionCenter.dismissCampaign(withID:)`, and its title wraps before that button; the card does not perform manifest selection or eligibility checks.
  - `KeyVox iOS/Views/Components/App/AppTintedScrollView.swift`, `KeyVox iOS/Views/Components/App/AppScrollMetrics.swift`, and `KeyVox iOS/Views/Components/App/AppTintedScrollIndicator.swift` own the reusable hidden-native-scroll-indicator wrapper and custom tinted scroll thumb used by the Home transcript box and the Speak reader's page. The wrapper takes its content insets per edge, can outline the thumb so it stays visible on a light page, and can fade its content out at an edge more content continues past, and can let content the system scrolls on above its top edge, under a bar, show and fade out there, through `KeyVox iOS/Views/Components/App/AppScrollEdgeFade.swift`, whose mask then reaches above the scroll view by that distance.
  - `KeyVox iOS/Views/Components/App/AppTranscriptBox.swift` is the transcript box inside a Home card, shared by the Speak Copied Text and Latest Transcription cards: selectable text that scrolls past 300 points behind the tinted scroll indicator and fades at an edge more text continues past, over a row of `AppRoundIconButton`s: Full Screen and Copy on the leading side and Close on the trailing side. Copy, backed by its own `CopyFeedbackController`, is always there and turns into a checkmark after a tap; Full Screen and Close show only when their actions are given, which only the Speak card does.
  - `KeyVox iOS/Views/Components/App/AppTranscriptSurface.swift` is that box's surface, a rounded cut-out filled with `AppTheme.screenBackground`, which the Latest Transcription card's empty and processing states also use.
  - `KeyVox iOS/Views/Components/App/AppRoundIconButton.swift` is a round icon-only button in the secondary button colors (`AppTheme.secondaryButtonFill` and `secondaryButtonStroke`, which `AppActionButton` also draws its secondary style with), with a tap area larger than its circle.
  - `KeyVox iOS/Views/Components/App/ScrollBottomHold.swift` keeps an `AppScrollScreen` still while held content gets shorter: it adds the lost height after the end of the content, only as much as keeps the screen from moving, and gives it back as the screen scrolls up or the held content grows; the held content takes its height from it, so both change in the same update.
  - `TTS/HomeTabView+TTS.swift` owns the main copied-text playback card layout, first-line title/help alignment, and loading-spinner handoff, and presents the Speak reader as a full-screen cover, which it closes when there is no transcript left. The card's header is two rows: the title and the controls in a `TTSCardHeaderLayout`, then the voice with the share button at the trailing edge, drawn over the row so it adds no height.
  - `TTS/TTSCardHeaderLayout.swift` lays out the header's top row: the controls keep the width they ask for at the trailing edge and the title takes the rest; a title taller than the controls starts level with their top, and a shorter one is centered beside them.
  - `TTS/HomeTabView+TTSShare.swift` shows the share button once `TTSManager.hasShareablePlayback` is true and hands the saved audio to Home's `TTSAudioShareController` on a tap.
  - `TTS/TTSShareAudioButton.swift` draws the share button: a plain icon at its trailing edge that gives way to a spinner while the file is being made, with a tap area as wide as a round Speak control, reaching up to the controls above its row and down to the playback row below it without taking up that room.
  - `TTS/HomeTabView+TTSTranscript.swift` owns transcript toggle behavior, staged expanded transcript presentation, and the Speak card's `AppTranscriptBox`, whose Full Screen button opens the Speak reader and whose Close button collapses the transcript.
  - `TTS/HomeTabView+TTSReader.swift` builds the Speak reader for the current transcript and hands it the Speak card's own transport button, playback row, and preparation progress slot for its dock.
  - `TTS/HomeTabView+TTSTransport.swift` owns the transport button's symbol, badge state, and action, replay and live scrubber gating, status copy, playback error presentation, and the idle monetization messaging for remaining free speaks or locked state; it builds `TTSTransportButton` and `TTSPlaybackRow` from them.
  - `TTS/TTSTransportButton.swift` draws the round transport button with its check mark badge and holds the diameter of Speak's round controls, and `TTS/TTSPlaybackRow.swift` draws the row under Speak's title: the playback bar while playback can be scrubbed, otherwise the status line with its percentage or the warning in its place, led in the Speak card and centered in the Speak reader's dock. The Speak card and the Speak reader's dock both show them.
  - `TTS/HomeTabView+TTSPresentation.swift` owns preparation presentation state, the preparation progress slot the Speak card and the Speak reader's dock both show, loading-spinner/progress thresholds, warm-runtime indicator state, button titles, shared installed-voice selection binding, the hidden Home voice-picker shortcut, the unlock-title fallback, the question-mark KeyVox Speak help presentation selection, and Home-scoped TTS actions.
  - `TTS/TTSScrubSettling.swift` holds the one tolerance for a released scrub: the bar holds the dropped position until playback reports a position within it, so a seek that lands a moment later never shows the old position in between, and a scrub released within it of where it began has not moved to a new position.
  - `TTS/TTSPlaybackScrubber.swift` is Speak's one playback bar for live and replay playback: it owns the drag, which seeks only when it starts on the thumb, moves the thumb with the finger from where it was, and is held at the seekable end, while a tap, or a drag that starts elsewhere on the bar, leaves playback where it is: only the thumb takes touches, so a scroll that starts elsewhere on the bar on the Home card scrolls Home; it also owns the hand-back after release, the one light haptic for a scrub released at a new position, and the time labels; `TTS/TTSScrubberTrack.swift` draws its played fill, the lighter generated fill, and the thumb, easing to a new total length.
  - `TTS/TTSReplayProgressScrubber.swift` feeds the bar during replay from playback progress, with all of the replay's audio generated and reachable.
  - `TTS/TTSLiveProgressScrubber.swift` feeds the bar the live seek timeline from playback progress while the synthesis is still generating.
  - `TTS/TTSPlaybackTimeLabels.swift` owns the playback bar's elapsed and total times.
- `KeyVox iOS/App/Feedback/CopyFeedbackController.swift`
  - Shared app-scoped copy interaction state for pasteboard writes, success haptics, copied-state timing, and reset behavior used by multiple UI surfaces without forcing them into one visual component.
- `KeyVox iOS/Views/HomeTabView/LastTranscriptionCardView.swift`
  - Latest transcription card: its title over an `AppTranscriptBox` with Copy only, or the same surface holding the processing spinner or the empty-state message.
- `KeyVox iOS/Views/Components/PlaybackVoicePickerMenu.swift`
  - Reusable installed-voice picker menu used by the hidden Home copied-text playback shortcut.
- `KeyVox iOS/Views/Components/InlineWarningRow.swift`
  - Shared yellow warning row treatment for inline caution copy, including the reused cellular-download warning shown across onboarding, KeyVox Speak setup, Home copied-text playback, and Settings model surfaces.
- `KeyVox iOS/Views/SpeakAnywhereSetup/`
  - The Speak Anywhere shortcut steps, shown by the Speak sheets and by the Speak settings cover.
  - `SpeakAnywhereSetupPage.swift` is the ordered step model: Shortcut Intro, Add Shortcut, Action Button Intro, Action Button Settings, Action Button Shortcut Option, Action Button Shortcut Selection, and Try It. It owns the steps shown on a device (Shortcut Intro, Add Shortcut, and Try It on a device without an Action Button), the step a guide moves to when its step stops being shown, each video's sentence, and the video asset names and sizes; three steps play the dictation guide's own videos.
  - `SpeakAnywhereSetupPageView.swift` shows a step: `ShortcutIntroView` for Shortcut Intro, `ShortcutSetupVideoPageView` for a video step, `SpeakAnywhereTryItView` for Try It.
  - `SpeakAnywhereTryItView.swift` owns the Try It page: the Speak mark in `SpeakMarkVoiceView`, which is live only while the page is showing and Speak is audibly playing and is given `TTSManager.currentPlaybackLoudness` to read; the instruction; the English passage with its Copy Text button; and the "You're all set" check shown when `ShortcutSpeakCoordinator.playedRunCount` rises while the page is showing, for a run with text or without.
  - `SpeakAnywhereSetupBrowsingView.swift` is the Speak settings cover: the steps the device shows in `ShortcutSetupPagerView` with close always available and buttons only on Add Shortcut and Action Button Shortcut Selection; when the system reports a hinge while an Action Button step is showing, it moves on to Try It. It marks itself as a Speak Anywhere setup on screen.
  - `SpeakAnywhereSetupPresenceModifier.swift` counts a view as a Speak Anywhere setup on screen for as long as it shows.
  - `SpeakAnywhereSetupCopy.swift` owns the steps' button titles and error alert wording; `SpeakAnywhereSetupErrorAlert.swift` shows the alert for a step that could not be carried out.
- `KeyVox iOS/Views/SpeakVoices/`
  - The full-screen KeyVox Speak voices screen the Speak Voice card in KeyVox Speak settings opens.
  - `SpeakVoicesScreen.swift` owns the layout (title and advice, the engine's card, the installed voices, the voices that can be added, and the bottom button that closes the screen), hides both voice sections until the shared engine is ready, and owns its own download and delete confirmation overlays, since a full-screen cover sits above the `MainTabView` ones. Every download and every delete asks first; a confirmed download of a failed install runs the repair path instead.
  - `SpeakVoicesEngineCard.swift` owns the engine's card: status, the download, delete, or repair button, the cellular warning, and the progress bar while the engine installs.
  - `SpeakVoicesInstalledSection.swift` owns the installed voices: each with its preview button and a check circle on the voice in use, chosen by tapping the row; the heading's button swaps the check circles for delete buttons.
  - `SpeakVoicesAddSection.swift` owns the voices that are not installed: each with its preview button, download size and download button, a progress ring and percentage while it downloads, or its error and a repair button after a failed install; the buttons are disabled while another install runs.
  - `SpeakVoicesSectionHeading.swift` owns a section heading with its optional trailing button; `SpeakVoicePreviewButton.swift` owns the play and pause button for a voice's bundled sample; `SpeakVoiceDownloadRing.swift` owns the progress ring; `SpeakInstallProgressText.swift` formats an install's percentage; `SpeakVoicesCopy.swift` owns the screen's wording.
- `KeyVox iOS/Views/Page/`
  - The shared full-screen page layer (theme, typography, layout, navigation toolbar, look panel, and text editor) reused by Scratch, the clip editor, and the Speak reader.
  - `PageToolbar.swift` is the shared page navigation toolbar (`pageToolbar`), in the shortcut guide's pattern: an inline bar with no title and no background, always placing Reading Options first on the leading side (opening the look panel (`PagePanelPresenter`) beside the on-screen frame the button reports, wherever the system drew it, and across the row or column the system laid the buttons in, read from whether Reading Options sits beside the page's content or above it so the panel covers none of them) followed by the caller's leading items, and Close alone on the trailing side. A second form also takes a drawer, opened by the caller-supplied leading item the page names (`drawerItemIndex`) and presented by `PagePanelPresenter`; it grows out of that item, wherever the system drew it (`PageToolbarBarItem`), takes all the room `PageDrawerPlacement` gives it beside the toolbar's buttons, for which Reading Options's frame stands, and says when it has closed (`onDrawerDismissed`).
  - `PageToolbarButton.swift` is the shared toolbar button in the system's own toolbar button style (required so iPhone Duo moves buttons into the status strip rather than keeping them in a top bar), drawn with an SF Symbol or a template image from the app's asset catalog, at a size of its own where its page gives one (Scratch sizes the Clips mark, and the Speak reader its dock toggle, Copy, and Copy's checkmark, to look as large as Close; the system draws a titled button's symbol at its own toolbar size whatever font its label gives it, but an image at the image's own size, so a symbol given a size is drawn as an image at that size, and an asset given a side is drawn to that side first), reading its tint (`pageToolbarTint`) from the environment. It is titled with its accessibility label so the system's More menu can list it when the toolbar has no room for it, and a titled button's tint (`PageToolbarIconTint.swift`) is the page's color in the toolbar, whose navigation stack `PageToolbarIconTintMarker.swift` marks, and the menu's text color in the More menu, which the system lays on the window outside that stack; the one button that reports its icon's on-screen frame (`onFrameChange`, used by Reading Options) keeps its icon alone, because the system draws a titled button itself and the SwiftUI label's frame no longer says where it is. A titled button turned off with `isEnabled` draws its own icon, since the system otherwise draws a turned-off icon in a faint color for the toolbar's dark scheme that does not show on a light page: the page's color faded in the toolbar, and the menu's turned-off color in the More menu (`PageToolbarIconTint.disabledColor`). Scratch's Add and Clear use it.
  - `PageToolbarBarItem.swift` finds the bar button the system made for one of the toolbar's leading items, by its place after Reading Options, from the page's own navigation item; its frame says where the system drew that item, which the page cannot measure for a titled button the system draws itself.
  - `PageToolbarLeadingContent.swift` defines `PageToolbarItem` (hiding the system's shared item background on iOS 26+), `PageToolbarLeadingContent`, and `@PageToolbarLeadingBuilder`, which emits each caller-supplied leading item in its own top-bar leading `ToolbarItem`.
  - `PageLayout.swift` holds shared page measurements: a text column 29 text sizes wide and never wider than `AppTheme.readableContentWidth`, page margins of 24 points under 600 points of width and 32 from there, edge fade length, look panel width and corner radius, the look panel's gap from Reading Options (`lookPanelGap`), and the margin the panels keep from the screen's edges, the buttons, and the keyboard (`panelMargin`).
  - `PageTextSize.swift`, `PageTheme.swift`, `PageFont+AppFont.swift`, and `PageLineSpacing.swift` are the presets: five text sizes (18 to 30 points), four themes (a page color and its text color each), three typefaces (the app's own, the system serif, and the system font, each at an exact size that does not follow the system text size; the typefaces themselves are `App/Page/PageFont.swift`, which the keyboard shares, and `PageFont+AppFont.swift` gives them the app's font, SwiftUI fonts, and names), and three line spacings, each a line height multiple per typeface that is reached by adding space to the typeface's own line height.
  - `PagePanelPresenter.swift` shows a page's panels, the look panel and the Clips drawer, from the page's content, and says when a panel has closed and is gone. The look panel's layer goes on the window above the page, so the keyboard stays up beside it and a touch outside it reaches none of the page's gestures; the drawer is presented by `PagePanelPresentationController.swift`, so the keyboard is put away while it is open. `PagePanelOverlayView.swift` is the layer each panel is laid on: it covers the screen and sets the panel where its placement puts it, never past `PageLayout.panelMargin` above the keyboard, over `PageLookPanelBackgroundView`, closing it on a touch outside it (any touch for the look panel, as a popover closes, and a tap for the drawer) or the VoiceOver escape gesture. `PageLookPanelHostingController.swift` hosts a panel and says when a presented panel is about to appear, before it is first drawn, which is when the drawer's opening starts; the look panel's starts as soon as its layer is on the window. A presented panel takes the status bar style of the page it is presented from. `PageLookPanelTransition.swift` is that opening and closing: the panel grows out of its point nearest the button that opens it, Reading Options for the look panel and the drawer's button for the drawer, and fades in as it grows, and shrinks back into it, on a spring. `PageLookPanelBackgroundView.swift` draws a panel's soft shadow and the thin dark line around its edge. `PageLookPanelEdge.swift` (`pageLookPanelEdge`) rounds the look panel's corners and draws the light along its top and bottom edges.
  - `PageLookPanelPlacement.swift` puts the look panel across the toolbar's buttons from Reading Options, `PageLayout.lookPanelGap` clear of it: under a row of buttons and to the side of a column of them, its middle as near the button's middle as the screen allows, `PageLayout.panelMargin` in from the screen's edges and above the keyboard while it is up. `PageDrawerPlacement.swift` gives the drawer all the room on the far side of the toolbar's buttons, `PageLayout.panelMargin` in from the screen's edges and from the buttons: under a row of buttons, from just under them, or under the status items where those reach lower (the top safe area: on an iPhone Duo's open inner display in portrait the buttons share the top row with the status items, which reach 82 points down, below the buttons' 58.5, measured on the iPhone Duo simulator, iOS 27.2), to the bottom of the screen; beside a column of them, from the top of the screen to the bottom, ending before the strip the system keeps for that column and the status items, which is the window's safe area on that side.
  - `PageLookPanel.swift` lays out the look panel's four rows on the app's dark card color, inside that edge; `PageTextSizeRow.swift` steps the text size between dots, `PageThemeRow.swift` shows a swatch per theme, and `PageLookOptionRow.swift` picks the font and the line spacing from tiles styled by `PageLookTile.swift` (the chosen tile in the app's yellow unless its row asks for another color), the line spacing ones drawn by `PageLineSpacingIcon.swift`.
  - `PageCopy.swift` holds the shared toolbar and look-panel wording.
  - `PageTextCount.swift` counts grapheme clusters and Foundation word boundaries for editable pages.
  - `PageTextEditor.swift` bridges the native text editor for Scratch and the clip editor: it applies the shared page look to typed and pasted text, strips formatting from paste, takes its VoiceOver name and bottom inset from its page, draws its cursor and selection in the page theme's text color, can take keyboard focus when it first appears, gives the keyboard the editor's own color scheme so it keeps it when it comes back after a panel, drawer, or sheet closes, and puts the keyboard away on a swipe down even while the text is too short to scroll.
- `KeyVox iOS/Views/Scratch/`
  - `ScratchView.swift` hosts the full-screen editor and presents its own Clear confirmation. Its toolbar supplies Add and the Clips drawer button (the Clips mark) after Reading Options, Add turned off while the page is empty, and the shared toolbar places Close on the trailing side. Clear sits alone in the trailing corner of a bottom toolbar without the system's shared item background (iOS 26+), turned off while the page is empty; the bottom toolbar is hidden while the keyboard is up (`KeyboardObserver`) and shows again once it goes away. Add opens a new clip's shape and color pickers (`ClipLookPickers`) above the page's text, which slide in from the top and push the text down, and swaps the toolbar's buttons for the clip editor's Delete and Save while they are open: Save saves the page's text exactly as written as a new clip in the chosen shape and color, closes the pickers, and leaves the page blank, and Delete closes them without making a clip. It presents the Clips drawer from the drawer button and opens the clip editor from the drawer as a sheet once the drawer has closed.
  - `ScratchPage.swift` sizes the `PageTextEditor` using `PageLayout` and puts `ScratchCountStrip.swift` along the bottom of the page, centered in the text column. The counts stay at the bottom of the screen, under the keyboard, and are hidden while the keyboard is up; the page ends above the room the system keeps clear along the bottom of the screen, so the counts move halfway down into it. Both counts come from `PageTextCount`.
  - `ScratchHomeButton.swift` draws the template Scratch mark from the app asset catalog. `ScratchCopy.swift` holds editor, count, and button copy, and `ScratchClearConfirmation.swift` defines the card for clearing the page.
- `KeyVox iOS/Views/Clips/`
  - `ClipsDrawer.swift` is the Clips drawer on the app's dark card: New Clip (`AppActionButton`, primary) pinned at the top, then every clip in an `AppTintedScrollView` that scrolls under it, the starred ones first in the user's order, a divider, and the rest, newest first; with no clips it shows its empty line. It scrolls to the clip it is given (`revealedClipID`) when it opens. A clip that is starred or unstarred fades out of its group and into the other while the clips around it close and open room, and starring or unstarring one plays a light haptic. It watches `ClipStore` itself and makes those changes inside its own animation, because it is presented apart from Scratch and an animation around a change made in Scratch does not reach it. A swipe on any clip shows Delete, and the drawer asks with `ClipDeleteConfirmation` before it deletes the clip.
  - `ClipsDrawerRow.swift` is one clip: its shape in its color (`ClipShapeIcon.swift`), one line of its text, and its star, with the measurements it shares with the keyboard's drawer from `ClipRowLook`; a tap on the clip opens it in the editor, a tap on the star stars or unstars it, and a swipe to the left slides it aside to show Delete (`ClipsDrawerSwipeToDelete.swift`, which also offers Delete to VoiceOver and is off while a starred clip is lifted). `ClipsDrawerStarredList.swift` holds the starred clips and moves one with a long press and a drag, the others making room (`ClipReorderLanding`, from `Packages/KeyVoxClips`, which the keyboard's drawer uses too) and the rest of the drawer fading while it moves, with a selection haptic each time the place it would land on changes.
  - `ClipEditorView.swift` is the clip editor, a sheet over Scratch in the page's own look (its page and text colors, typeface, text size, and line spacing): the shape (`ClipShapePicker.swift`, every `ClipShape`) and color (`ClipColorPicker.swift`, every `ClipColor`) pickers, set above the text by `ClipLookPickers.swift`, which Scratch's Add also shows, each with the chosen one drawn in `ClipPickerSelectionStyle.swift` (a white tile with a black shape on a dark page, and on a light page a slightly darker shade of the page itself with the shape in the clip's own color), in `PageLookOptionRow` tiles above a `PageTextEditor`, Delete on the leading side of the toolbar, and Close on the trailing side, which turns into a save disk (`keyvox-save-disk`) once there is something to keep: any edit to an existing clip, or text in a new one. Each change is saved as it is made, and a new clip that is empty when the editor goes away is deleted, so a blank new clip is never kept. A new clip opens with the keyboard up and an existing one without it. It presents its own Delete confirmation (`ClipDeleteConfirmation.swift`) above the editor, except for a blank new clip, which Delete closes at once. `ClipEditorItem.swift` is the clip it opens with and whether it is new.
  - `ClipColorAppearance.swift` gives each `ClipColor` its iOS system color (`App/Clips/ClipColor+SystemColor.swift`) in its dark appearance, which every Clips surface in the app uses. `ClipsCopy.swift` holds the drawer, editor, Add button, shape, and color wording.
- `KeyVox iOS/Views/SpeakReader/`
  - The Speak-only full-screen reader for a Speak transcript, opened from the Speak card's transcript box, built on `Views/Page/`.
  - `SpeakReaderView.swift` is the screen: a `NavigationStack` holding `SpeakReaderPage` and, under it, `SpeakReaderDock`, on the theme's page color, using `pageToolbar` with `SpeakReaderDockButton` and `SpeakReaderCopyButton` as its leading items and `PageLookPanel` as its look panel. It holds whether the look panel is open, animates the dock away and back while the page takes and returns its room, reads the look and dock visibility from `PageLookStore` in the environment, and keeps its controls in the app's dark look on every page while a light page asks only for a light navigation toolbar and dark status bar content.
  - `SpeakReaderPage.swift` shows the transcript, selectable, in one centered column in the chosen look, inside `AppTintedScrollView` with, on a light page, an outlined scroll thumb. The system insets the text below the navigation toolbar and scrolls it on under the toolbar and the status bar; the page hands the scroll view the top safe area inset so that text shows there, fading out toward the top of the screen, and it fades over a short length at the bottom. On iOS 27 it keeps the toolbar from minimizing as it scrolls.
  - `SpeakReaderDock.swift` is an app card on the screen background, floating over the page whatever its theme, that holds the playback controls the presenter hands the reader and owns its own maximum width and side margin.
  - `SpeakReaderDockVisibility.swift` is whether the dock shows, shown or hidden, saved and synced in `PageLookStore` so the reader opens with the dock as the user last left it.
  - `SpeakReaderDockButton.swift` and `SpeakReaderCopyButton.swift` are Speak's leading `PageToolbarButton` items: the dock visibility toggle (first caller-supplied item) and whole-transcript Copy backed by its own `CopyFeedbackController`.
  - `SpeakReaderCopy.swift` holds the Speak-only toolbar wording.
- `KeyVox iOS/Views/Components/SpeakMark/`
  - The Speak mark drawn in code on its 100-unit square (`SpeakMarkGeometry.swift`): `SpeakMarkBodyShape.swift` is the speaker, `SpeakMarkWaveShape.swift` is the wave, whose rises and dips scale with an animatable amplitude around the line it rests on while its ends and thickness stay put, and `SpeakMarkView.swift` puts them together. At amplitude 1 it is the mark as drawn in the `speak-mark` asset. `SpeakMarkVoiceView.swift` moves the mark with a voice: while the voice is live, a `TimelineView` reads its level once a frame and the wave and the mark's glow ease to it, easing in from the resting shape over the voice's first moments rather than jumping to its first level; when the voice stops they ease back to the resting shape, and nothing is read.
- `KeyVox iOS/Views/Components/ShareSheetPresenter.swift`
  - Shows the system share sheet for a file once its binding holds one, and clears the binding when the sheet closes. The sheet opens over whatever is on screen and points at the view itself, which is what an iPad shows it beside; the Speak card places it under the share button. A file that arrives while the view is off screen is dropped.
- `KeyVox iOS/Views/Components/NativeActivityIndicator.swift`
  - UIKit-backed spinner used when SwiftUI's default progress presentation is not visually centered enough for fixed-size controls.
- `KeyVox iOS/Views/ThirdPartyNoticesView.swift`
  - Non-dismissable legal notices sheet with the shared top-right close affordance, rendering the bundled repo-root `THIRD_PARTY_NOTICES.md` markdown inside app-styled readable text.
- `KeyVox iOS/Views/KeyVoxSpeak/`
  - Dedicated feature folder for the shared KeyVox Speak presentation surface.
  - `KeyVoxSpeakSheetView.swift` owns the shared shell, the scene list (Speak's own scenes, the Speak Anywhere steps as `Scene.speakAnywhere`, and the paste scene), the `IntroPresentation` presets (the intros and the re-invite built from every Speak Anywhere step, of which the sheet shows the steps the device shows, and `pasteSetup`, the paste page on its own), pager state, the app's yellow `AppPageIndicator` page dots in place of the system page dots (shown when more than one page is displayed; tapping a dot jumps to that page), pinned bottom CTA area (which ends a sheet on the Try It page with a Speak Anywhere button), unlock action, restore action, mode-specific chrome, and sheet-level download confirmation overlay so pinned controls are covered while confirmation is active. It pages through `ShortcutSetupPagingView`, the shortcut guide's pager, which does not clip its pages: every page stops above the dots and the button, and a shortcut video starts as far down the sheet as the guide's navigation bar is tall and runs on behind the dots and the button to the bottom of the sheet, so it sits and ends exactly as in the dictation shortcut guide's sheet. For that height the sheet carries the guide's own navigation bar (`shortcutSetupNavigationBar`), empty and unseen, and lays its content out up to the top of the sheet as if the bar were not there, so its own pages and its close button stay where they were. A sheet that includes the Speak Anywhere steps marks itself as a Speak Anywhere setup on screen.
  - `KeyVoxSpeakSheetView+SpeakAnywhere.swift` resolves the bottom button's action on a Speak Anywhere step through `SpeakAnywhereSetupFlowRules` and runs Add Shortcut and Open Settings through the sheet's `SpeakAnywhereSetupController`; a step that ends the sheet, as Try It does, shows the sheet's finishing button.
  - `KeyVoxSpeakSceneAView.swift`, `KeyVoxSpeakSceneBView.swift`, and `KeyVoxSpeakSceneCView.swift` own the intro and setup pages, matching the onboarding-scene split pattern. Scene B's header puts the Speak icon beside the title while the title and subtitle each fit on one line there, and above it otherwise; its shortcuts row leaves the Action Button out on a device without one. Scene C requests setup downloads through the sheet-owned confirmation path instead of starting downloads directly.
  - `KeyVoxSpeakPageTitleTextSize.swift` caps how far the Speak pages' large titles grow with the person's text size, so a title word never breaks across lines; other text keeps growing.
  - `KeyVoxSpeakPasteSceneView.swift` owns the paste page that shows how to set Paste from Other Apps to Allow, with the `PasteFromOtherApps` looping video (its aspect ratio lives in one named constant), a placeholder card until the video is ready, and the translated caption when `SetupVideoCaption.isShown`. The sheet owns its Open Settings action and, after the person returns from Settings, switches the button to Next where a page follows the paste page and to the flow's finishing action where it is last. It is the only page of the one-time `pasteSetup` sheet and the last page of every help presentation once iOS has asked to paste during a Speak read; before that, help presentations leave it out, and the intros always leave it out.
  - `KeyVoxSpeakFasterSceneView.swift` owns the page that tells people who already set up Speak that it is now much faster, works anywhere, and offers the number of voices in `AppSettingsStore.TTSVoice.userFacingCases`, which leads into the Speak Anywhere steps. It is also the first page of the Speak re-invite, which continues to Scene A for people who never used Speak, then the setup page. Scenes A and C take their voice counts from the same list.
  - `KeyVoxSpeakUnlockScene.swift` owns the shared unlock-mode scene model so unlock copy and CTA rules stay centralized across wrappers.
  - `KeyVoxSpeakInstallCardView.swift` owns the shared PocketTTS setup card used by scene C, including shared-model install, featured-voice install, progress, and repair actions, in one card with a full-width action button at the bottom. It requests a combined engine-plus-voice confirmation only when the shared Speak engine is missing, otherwise it requests the voice-only confirmation.
  - `KeyVoxSpeakIntroSheetView.swift` is the thin post-onboarding intro wrapper around the shared sheet.
  - `TTSUnlockSheetView.swift` is the thin unlock-mode wrapper around the same shared sheet for Home and Settings purchase entry points.
- `KeyVox iOS/Views/KeyVoxVibes/`
  - Dedicated feature folder for the shared KeyVox Vibes presentation surface.
  - `KeyVoxVibesSheetView.swift` owns the shared pager shell, intro/unlock/info mode selection, the `AppPageIndicator` page dots shown above the bottom CTA area when a mode has more than one scene (tapping a dot jumps to its scene; the dots fade in with the bottom CTA), bottom CTA area, model-availability CTA rules, sheet-level Vibes AI download confirmation, unlock action, restore action, and close behavior.
  - In info mode, the sheet keeps a bottom `Vibe Now` CTA that dismisses the usage refresher for already-unlocked users.
  - `KeyVoxVibesSceneAView.swift`, `KeyVoxVibesSceneBView.swift`, and `KeyVoxVibesSceneCView.swift` own the swipeable intro pages for what Vibes is, what it does, and how the local trial starts. Scene B's header puts the Vibes icon beside the title while the title and subtitle each fit on one line there, and above it otherwise.
  - `KeyVoxVibesPageTitleTextSize.swift` caps how far the Vibes pages' large titles grow with the person's text size, so a title word never breaks across lines; other text keeps growing.
  - `KeyVoxVibesSceneCView.swift` also owns the compact Vibes AI install card shown when the local model is missing, including progress/error presentation, confirmed download requests, repair action, graceful collapse when install readiness arrives, and the active-trial recovery subtitle variant.
  - `KeyVoxVibesUnlockScene.swift` owns the unlock scene, including active-trial remaining-time copy.
  - `KeyVoxVibesIntroSheetView.swift` is the thin post-onboarding intro wrapper around the shared sheet.
  - `KeyVoxVibesUnlockSheetView.swift` is the thin unlock-mode wrapper around the same shared sheet for Style tab and keyboard locked-tap entry points, including direct unlock-scene recovery and model-gated continue behavior when an unlocked user is missing Vibes AI.
- `KeyVox iOS/Views/LanguageList/`
  - The shared full-screen language list the dictation language picker and the keyboard languages screen use.
  - `LanguageListScreen.swift` owns the layout (the caller's header, the search field, the card of languages, and the bottom action button, disabled until a language is checked), search filtering, and checking a language, with single or multiple selection; with multiple selection the checked languages show first in their order and the list below holds the rest.
  - `LanguageListSelectedCard.swift` owns the "Selected" card: each checked language with a handle that drags it to another place, VoiceOver Move Up and Move Down actions, and unchecking by tap.
  - `LanguageListRow.swift` owns one language row with its check circle; `LanguageListSearchField.swift` owns the search field; `LanguageListOption.swift` is one language's identifier and shown name.
- `KeyVox iOS/Views/DictionaryTabView/DictionaryTabView.swift`
  - Dictionary UI plus editor flow built around the shared `AutoFocusTextField`, feature-local sort state, and the app-owned `KeyboardObserver`.
- `KeyVox iOS/Views/StyleTabView.swift`
  - Style tab composition for Lists, Paragraphs, and the KeyVox Vibes section.
- `KeyVox iOS/Views/StyleTabView+KeyVoxVibes.swift`
  - KeyVox Vibes card, style picker, selected style summary, style description, examples, and purchase row.
  - Consumes `KeyVoxVibesAccessMatrix` so main-card content, CTA visibility, card actions, recovery destinations, and dynamic trial/unlock text stay centralized and testable without string assertions.
  - Uses the shared Vibes trial remaining-time formatter for active-trial status while keeping the card sentence local to the Style tab.
  - Keeps selected Vibe displayed as `None` until both Vibes access and local Vibes AI readiness are active, and exposes an install entry point when the model is missing.
- `KeyVox iOS/Views/SettingsTabView/SettingsTabView.swift`
  - Top-level settings composition: the Dictation, Keyboard, and KeyVox Speak rows, the KeyVox Vibes AI card, then the About sections.
  - Receives the app-shell deletion and download request bindings from `MainTabView`. Owns the third-party notices sheet and registers navigation destinations. An `AppTabRouter` model-section request opens Dictation with its model card expanded.
- `KeyVox iOS/Views/SettingsTabView/SettingsDestination.swift`
  - The Dictation, Keyboard, keyboard Languages, keyboard Toolbar, and KeyVox Speak screens the Settings tab pushes onto its navigation stack, including Keyboard settings opened at one of its sections.
- `KeyVox iOS/Views/SettingsTabView/KeyboardSettingsSection.swift`
  - The Keyboard settings sections another screen can bring into view: Classic Theme and Compact Keys.
- `KeyVox Keyboard/Core/KeyboardToolbarMode.swift`
  - Central warning-priority resolver for the keyboard toolbar: dictation model missing, dictation model action required, Full Access missing, microphone permission missing, then branded.
  - Required app updates are not a keyboard toolbar mode, so dictation stays available from the keyboard while the containing app shows its forced-update prompt.
- `KeyVox iOS/Views/SettingsTabView/SettingsTabView+General.swift`
  - The Dictation, Keyboard, and KeyVox Speak rows that open `DictationSettingsView`, `KeyboardSettingsView`, and `KeyVoxSpeakSettingsView`.
- `KeyVox iOS/Views/SettingsTabView/DictationSettingsView.swift`
  - Dictation settings screen opened from the Dictation row: the session card, the dictation model card, then the microphone preference.
  - Owns the full-screen Dictation Shortcut reference-guide and language-picker presentations, defers automatic KeyVox Vibes and KeyVox Speak introductions while the guide is open, and expands and scrolls to the model card when a model-section request arrives.
- `KeyVox iOS/Views/SettingsTabView/DictationSettingsView+General.swift`
  - Dictation Timeout, Live Activities, and the Dictation Shortcut setup-guide entry point in the session card, plus the built-in microphone preference.
- `KeyVox iOS/Views/SettingsTabView/DictationSettingsCopy.swift`
  - Copy owner for the Dictation settings screen and the Settings row that opens it.
- `KeyVox iOS/Views/SettingsTabView/KeyboardSettingsView.swift`
  - Keyboard settings screen: single-line typing toggles for keyboard haptics (hidden on iPad), auto-capitalization, auto-correction, caps lock, predictive text, swipe typing, the emoji keyboard, and the period shortcut, then the Languages row that opens `KeyboardLanguagesSettingsView`, then the Toolbar card (`KeyboardToolbarCard`) that opens `KeyboardToolbarScreen`, then Classic Theme, Split Keyboard (only on a device with a hinge, from `AppHingePresence`) with the Left-Handed Number Pad toggle under a thin divider in its card, Compact Keys, and Open on 123 with descriptions, then Reset Learned Words through the shared deletion confirmation.
  - The Classic Theme toggle switches the saved keyboard theme between Classic and KeyVox.
  - Opened through `SettingsDestination.keyboardSection`, it scrolls that `KeyboardSettingsSection` as high on screen as it can go once the screen has finished appearing, then glows it once with `appHighlightGlow`.
- `KeyVox iOS/Views/SettingsTabView/KeyboardLanguagesCard.swift`
  - The Languages card of the keyboard's Languages settings: the typing language by name when there is one, or how many there are, with a Change button that opens `KeyboardLanguagesScreen` full screen, and a description under them saying that choosing more than one lets the user switch between them from the keyboard anytime.
- `KeyVox iOS/App/Clips/ClipColor+SystemColor.swift` and `ClipRowLook.swift`
  - What the app's Clips drawer and the keyboard's share about how a clip is drawn: the iOS system color that stands for each `ClipColor`, which each surface draws in its own appearance, and the measurements of a clip's row or tile (the square its shape sits in, the shape's size, the gap to its text, the text size, how long a press lifts it, and how a lifted clip grows and casts its shadow). Shared by the containing app and the keyboard extension.
- `KeyVox iOS/App/Page/PageFont.swift`
  - The three typefaces a page can be set in, each saved by its raw value, and the UIKit font for one at an exact size given the caller's own font for the app's typeface. Shared by the containing app and the keyboard extension, whose Clips drawer shows the user's words in the typeface chosen for pages.
- `KeyVox iOS/App/KeyboardToolbar/KeyboardToolbarButton.swift`
  - The microphone's three button styles (`KeyboardToolbarMicrophoneStyle`: Large Circle at two spaces as the default, Small Circle at one space, and Square at one space) and the buttons the keyboard's toolbar offers, the microphone among them, in catalog order, each saved by its raw value, with how many spaces it takes for a given microphone style and whether it is required. Shared by the containing app and the keyboard extension.
- `KeyVox iOS/App/KeyboardToolbar/KeyboardToolbarLayout.swift`, `KeyboardToolbarLayout+Moves.swift`, and `KeyboardToolbarLayout+Placement.swift`
  - The toolbar layout: the space each button starts in, counted from the left, its `microphoneStyle` (defaulting to Large Circle), its rules (Settings and the microphone present, every button inside the ten spaces, no shared space), the default layout, the starting layout mirrored for the left-handed number pad, and `settingMicrophoneStyle(_:)` (keeping buttons in place on same-width switches, anchoring to the nearer edge when shrinking, and sliding buttons toward the nearest empty space when switching to Large Circle), and which half of the toolbar a space is in (`isInRightHalf(space:)`), which the microphone's style change and the keyboard's Clips drawer go by. `+Moves` owns where a button may move by dragging or one step at a time, trades included; `+Placement` owns putting a button into an empty space, removing one, and replacing one. Shared by the containing app and the keyboard extension.
- `KeyVox iOS/App/KeyboardToolbar/KeyboardToolbarLayoutStorage.swift`
  - How a layout (its start spaces and microphone style) is saved in the App Group defaults and in iCloud, and how a saved layout is read: legacy start-spaces dictionaries and unknown microphone styles default to Large Circle, an unknown button is left out, and nothing saved or a layout that breaks the rules gives the starting layout. Shared by the containing app and the keyboard extension.
- `KeyVox iOS/App/KeyboardToolbar/KeyboardToolbarButton+Catalog.swift` and `KeyboardToolbarButtonGroup.swift`
  - The containing app's catalog of each toolbar button's name, icon, description, gallery group, and search words, the VoiceOver names of the three microphone button styles, the buttons the gallery offers (every one that can leave the toolbar), and the gallery's groups in display order (Dictation, KeyVox, Typing).
- `KeyVox iOS/App/KeyboardToolbar/KeyboardToolbarGallerySearch.swift`
  - The button gallery's search: which of the buttons it offers match the typed text and in what order.
- `KeyVox iOS/App/KeyboardToolbar/KeyboardToolbarGalleryFilter.swift`
  - What the gallery shows while its search field is empty, chosen with its chips: every button, the new ones, or one group's.
- `KeyVox iOS/App/KeyboardToolbar/KeyboardToolbarNewButtons.swift`
  - Which toolbar buttons are marked New: the buttons the current update adds (Clips), new while this device has not shown them and they are off the toolbar, and how the shown buttons are saved in the App Group defaults on each device, never synced.
- `KeyVox iOS/App/KeyboardToolbar/KeyboardToolbarEditor.swift`, `KeyboardToolbarMessage.swift`, `KeyboardToolbarEffects.swift`, and `KeyboardToolbarDrop.swift`
  - The Toolbar screen's state owner: the layout shown, selection, microphone style changes, the panel's message, the gallery with its highlighted space and chosen chip, replacing, the buttons marked New for the visit, and the counted one-off motions, with every action saved to `AppSettingsStore` and given its haptic and VoiceOver announcement; the refusals the panel explains; and where a dragged button was let go.
- `KeyVox iOS/App/KeyboardLanguages/KeyboardBundledLetterLayouts.swift`
  - The top letter row of a bundled letter layout, read from the keyboard extension's copy of the typing data through `LetterKeyLayoutFile`.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarScreen.swift`
  - The Toolbar screen pushed from Keyboard settings, one page that scrolls as a whole: the toolbar card with the preview and panel, the notes, the Add a Button card, Reset to Default with its confirmation, the gallery sheet, and the nudge each time the screen is entered.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarPreview.swift`, `KeyboardToolbarPreviewRow.swift`, `KeyboardToolbarDragGesture.swift`, `KeyboardToolbarLetterRow.swift`, and `KeyboardToolbarRowGeometry.swift`
  - The picture of the user's toolbar that is the editor: the tray, the interactive row of buttons, the microphone among them, and empty spaces with their taps, drags, and VoiceOver actions, the sideways slide that lifts a button while a slide up or down scrolls the page, the dimmed top letter row of the user's keyboard, and the row's column geometry.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarKeyFace.swift`, `KeyboardToolbarMicrophoneFace.swift`, `KeyboardToolbarEmptySpace.swift`, `KeyboardToolbarMagnifiedKey.swift`, `KeyboardToolbarButtonEffects.swift`, and `KeyboardToolbarPlacement.swift`
  - The pieces the pictures are drawn from: a button as its real key, the microphone in its chosen button style (Large Circle, Small Circle, or Square), an empty or targeted space, the lifted key, the shake, nudge, pulse, and glow, and placing a view at a frame.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarLook.swift`, `KeyboardToolbarPicture.swift`, `KeyboardPhoneAppearanceReader.swift`, and `KeyboardToolbarMotion.swift`
  - The keyboard's colors for a theme and appearance, resolved from the keyboard's own `KeyboardStyle`; what a picture of the toolbar is drawn from; the phone's own light or dark appearance, read from the screen because the app's screens are always dark; and the screen's animations with their Reduce Motion forms.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarPanel.swift`
  - The text and actions under the preview for the current state, its text always in full, with the microphone's Button Style card when the microphone is selected, the selected button's Move row and Remove button or the lock line of a button that always stays, and the icon, name, and description summary of a button that the gallery's details share.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarMicrophoneStyleRow.swift`, `KeyboardToolbarMoveRow.swift`, `KeyboardToolbarRemoveButton.swift`, and `KeyboardToolbarRestingGuide.swift`
  - The panel's pieces: the Button Style card for the microphone (Large Circle, Small Circle, and Square drawn as the real button, dimming Large Circle with an inline warning when no space is empty), the Move row with its hint and joined left and right arrow pill, the full-width red-tinted Remove button, and the resting guidance with its arrows badge.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarCard.swift`, `KeyboardToolbarMiniature.swift`, and `KeyboardToolbarAddButtonCard.swift`
  - The Toolbar card of Keyboard settings with its New capsule while the current update adds a button not yet shown, and its small picture of the current toolbar (reflecting the microphone's chosen style), and the Toolbar screen's Add a Button card with its New capsule while the gallery holds a new button.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarGallerySheet.swift`, `KeyboardToolbarGalleryGrid.swift`, `KeyboardToolbarGalleryRows.swift`, `KeyboardToolbarGalleryTile.swift`, `KeyboardToolbarGalleryTileName.swift`, `KeyboardToolbarGalleryDetails.swift`, `KeyboardToolbarGalleryChips.swift`, and `KeyboardToolbarGallerySearchField.swift`
  - The Add a Button sheet: its two heights, header, hint, search field, and chips (All, New, and the groups) over the New section and group sections of tiles, the grid's columns and rows for a width and text size, a tile drawn as its real key with a New capsule on a new button, its name never broken inside a word (on one line when it fits, otherwise broken only after its hyphens, and shrunk evenly when a line still does not fit), and the details that open under a tile's row, a new button's only in the New section, with Add to Toolbar or Move Here.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarNewBadge.swift`
  - The yellow New capsule beside a card's title and, smaller, on a new button's gallery tile.
- `KeyVox iOS/Views/KeyboardToolbar/KeyboardToolbarCopy.swift`
  - The wording of the Toolbar screen, the gallery, the Toolbar card, and their VoiceOver labels and announcements.
- `KeyVox iOS/Views/SettingsTabView/KeyboardLayoutsCard.swift`
  - The Layout card of the keyboard's Languages settings, with one Change menu: one language shows its layout and the menu lists the layouts it offers in Apple's order, default first, with no menu when it offers one layout; several languages show a description in place of the layouts, and the menu lists every language in space-bar order with its layout under its name, each opening its layouts unless it offers only one. Layouts show by the name the system's settings show for them (`KeyboardLetterLayoutName`).
- `KeyVox iOS/Views/SettingsTabView/KeyboardLanguagesSettingsView.swift`
  - The keyboard's Languages settings screen, opened from the Languages row of Keyboard settings: `KeyboardLanguagesSettingsContent` on a scrolling page with the inline Languages title.
- `KeyVox iOS/Views/SettingsTabView/KeyboardLanguagesSettingsContent.swift`
  - The keyboard's language settings, shared by the Languages settings screen and the onboarding keyboard language step: the Languages card, then the Layout card; while more than one language is selected, the language switch video sits above them and the centered yellow warning line saying how to switch (`InlineWarningRow`) below them, following the languages checked in the open language list so they are in place before it closes. Owns the full-screen keyboard language list presentation.
- `KeyVox iOS/Views/SettingsTabView/KeyboardLanguageSwitchVideo.swift`
  - The looping `LanguageSwitchHint.mov` above the cards of the keyboard's Languages settings while more than one language is selected, with no card of its own: a swipe across the space bar flipping the keys to the next language, sized so the keyboard's panel takes the cards' width and its clear margin reaches past them, except that in a scroll view wider than it is tall (such as the unfolded iPhone Duo) the panel is kept no taller than 40% of the scroll view's height and centered, with a VoiceOver description and no caption.
- `KeyVox iOS/Views/SettingsTabView/KeyboardLanguagesSettingsCopy.swift`
  - Copy owner for the keyboard's Languages settings screen and the Keyboard settings row that opens it.
- `KeyVox iOS/Views/SettingsTabView/KeyboardLanguagesScreen.swift`
  - The shared language list with multiple selection over the bundled typing languages, alphabetical by name; Done saves the checked languages in their order.
- `KeyVox iOS/Views/SettingsTabView/KeyboardSettingsCopy.swift`
  - Copy owner for the Keyboard settings screen and the Settings row that opens it.
- `KeyVox iOS/Views/SettingsTabView/SettingsValueRow.swift`
  - Shared settings-row layout for a setting's current value: an icon, a title, the value under it, trailing content such as a Change button, and an optional description under them styled like `SettingsRow`'s.
- `KeyVox iOS/Views/SettingsTabView/SettingsRow.swift`
  - Shared settings-row layout with mutually exclusive SF Symbol and template-rendered asset icon support, optional content right after the title, and an optional description for single-line rows.
- `KeyVox iOS/Views/SettingsTabView/DictationSettingsView+Model.swift`
  - Release-facing `Dictation Model` section, provider selection, per-model install actions, and not-installed size labels.
  - Attaches the Language section beneath the model card: Whisper uses the shared model catalog for its picker, while Parakeet remains visible as Auto Detect with FAQ guidance because it has no native forced-language selection.
- `KeyVox iOS/Views/SettingsTabView/KeyVoxSpeakSettingsView.swift`
  - KeyVox Speak settings screen opened from the KeyVox Speak row: the card with the Speak Timeout and the Speak Anywhere row, then the Speak Voice card.
  - Owns the full-screen Speak Anywhere setup presentation and defers the automatic KeyVox Vibes and KeyVox Speak introductions when it opens and when the app comes back to it.
  - Owns the full-screen voices screen (`SpeakVoicesScreen`) the Speak Voice card opens, and blocks the app review request while either full-screen presentation shows.
- `KeyVox iOS/Views/SettingsTabView/KeyVoxSpeakSettingsView+Timeout.swift`
  - The Speak settings card: the Speak Timeout, then, under a divider, the Speak Anywhere row, the way the Dictation settings card holds the Dictation Shortcut row.
- `KeyVox iOS/Views/SettingsTabView/KeyVoxSpeakSettingsView+SpeakAnywhere.swift`
  - The Speak Anywhere row, with the Speak mark and a Set Up button that opens the Speak Anywhere steps, and the deferral of automatic feature introductions while they show.
- `KeyVox iOS/Views/SettingsTabView/KeyVoxSpeakSettingsView+Voices.swift`
  - The `Speak Voice` card: the voice in use, a Change button that opens the voices screen (a Set Up button while no voice is installed), a description that follows the install state, and the `KeyVox Speak Unlimited` unlock row beneath while Speak is locked.
- `KeyVox iOS/Views/SettingsTabView/KeyVoxSpeakSettingsCopy.swift`
  - Copy owner for the KeyVox Speak settings screen and the Settings row that opens it.
- `KeyVox iOS/Views/SettingsTabView/SettingsTabView+VibesAI.swift`
  - Release-facing `KeyVox Vibes AI` model card placed below the KeyVox Speak row, with download/delete/repair actions, confirmation handoff, install progress, percentage text, failure copy, and animated progress collapse.
- `KeyVox iOS/Views/SettingsTabView/SettingsTabView+About.swift`
  - Rate-and-review, GitHub support, shared Speak/Vibes restore-purchases, version footer, and third-party notices launcher extracted from the settings root view.
- `KeyVox iOS/Views/Components/DeletionConfirmation.swift`
  - Shared destructive confirmation overlay. A screen supplies a binding to its own optional `DeletionConfirmationItem` and performs the confirmed action. The overlay dismisses the keyboard on appearance and moves accessibility focus to Cancel. `DeletionConfirmationItem.swift` defines the title, message, and confirm button contract and holds the shared Delete and Reset button titles.
- `KeyVox iOS/Views/Components/DownloadConfirmation.swift`
  - Shared non-destructive download confirmation component used before model and voice downloads. It carries separate copy for Whisper Base, Parakeet TDT v3, KeyVox Vibes AI, the Speak engine, individual Speak voices, and combined first-use Speak engine-plus-voice setup.
- `KeyVox iOS/Views/Components/ModelDownloaderCardView.swift`
  - Compact reusable app-styled model downloader card with title row, subtitle/status text, right-aligned progress percentage, progress bar, error text, and a full-width action button at the bottom while no download is in progress. Vibes scene C and the Vibes unlock scene use it for the inline Vibes AI install surface.
- `KeyVox iOS/Views/Components/AppUpdatePrompt.swift`
  - Shared custom update prompt component used by the root app shell instead of the native system alert so optional and forced update prompts match the app's modal overlay styling.
- `KeyVox iOS/Views/ReturnToHostView.swift`
  - One-time post-cold-launch host-return guidance screen during a live session handoff.
  - Includes a top-right dismiss control for returning to the Home surface without waiting for an external host-app switch.
  - Lays out through `ReturnToHostAdaptiveLayout`.
- `KeyVox iOS/Views/ReturnToHostAdaptiveLayout.swift`
  - Chooses the return-to-app layout from the whole display's shape: text beside the video on a display wider than it is tall, the usual layout with the video held at full size or else the tighter layout on a squat display, and otherwise the usual layout; every layout holds its text at the standard size.
  - Locates the fold from the active top-to-bottom division the system reports, or else the middle of the display.
- `KeyVox iOS/Views/ReturnToHostLayoutMetrics.swift`
  - Spacing, text size, video sizing, and fold position for the usual, full-size, tighter, and side-by-side return-to-app layouts.
- `KeyVox iOS/Views/ReturnToHostSideBySideLayout.swift`
  - Places the text left of the video with the gap between the text and the video's drawing centered on the fold, and centers anything below them on the fold, or under the video while the fold is active.
- `KeyVox iOS/Views/Components/HuggingWidthLayout.swift`
  - Layout that wraps content to a maximum width while taking only the width the content uses; side-by-side return-to-app text uses it.
- `KeyVox iOS/Views/Components/App/AppReadableWidth.swift`
  - On iPad, centers a view in a column no wider than `AppTheme.readableContentWidth`; `AppScrollScreen`, onboarding screens, the Dictation Shortcut guide, and the Dictionary list use it.
- `KeyVox iOS/Views/Components/App/AppSheetBottomPadding.swift`
  - On iPad, leaves space under the KeyVox Speak and KeyVox Vibes sheets' bottom buttons.

### Keyboard Extension

- `KeyVox Keyboard/App/KeyboardViewController.swift`
  - Extension controller and top-level keyboard surface owner.
  - Owns toolbar mode switching, full-access instructions presentation, warm/cold app launch behavior, onboarding presentation reporting, Caps Lock, Vibes key cycling, missing-model Vibes recovery launch, dictionary/settings tab launch, the KeyVox Speak setup launch when no Speak voice is ready, the letter/number/symbol page, keys mode and controller-view height, emoji panel state, whether the Clips drawer is open, trackpad cursor movement (reading trackpad mode from the key grid, which owns it), and insertion.
  - On each layout pass reads the display kind through `KeyboardDisplay` and the Display Zoom through `KeyboardDisplayZoom`, decides landscape from `KeyboardScreenShape`, and shows its own globe key whenever the system asks for one; on each UI update applies the saved keyboard theme as a `KeyboardThemeTrait` override.
  - Waits for the host's first `textDidChange(_:)` after appearing before reading the focused field, then prepares typing for that field; a later change of the field's typing traits starts the new field fresh.
  - Empties the shared emoji renderer on a memory warning.
  - Hands the root view the split state and, while a split or join made with two fingers is applied, that gesture, so the keys flip after the fingers.
  - Tracks whether the latest dictation is still untouched and whether the field holds letters, which together decide whether the toolbar offers suggestions or the dictation accessories.
  - Missing-model taps open `keyvoxios://vibes/model-recovery`; access-aware recovery scene selection remains app-owned by `KeyVoxVibesPurchaseController`.
- `KeyVox Keyboard/App/KeyboardViewController+AccentKey.swift`
  - The typing language's accent key: relabels it after every change to the text, at once with the letter's usual mark and then with the mark the dictionary's words choose, and puts a mark typed with it or picked from its popup on the letter before the cursor.
- `KeyVox Keyboard/App/KeyboardViewController+RescuedDictation.swift`
  - Offers a dictation finished in the background after its keyboard went away: shows it across the suggestion bar when the keyboard appears or when it arrives, inserts it on tap, and, once it has been on screen, stops offering it when the user types, deletes, or picks an emoji, or when the keyboard is dismissed.
- `KeyVox Keyboard/App/KeyboardViewController+Split.swift`
  - The split keyboard's state where the keyboard is now, from the display, landscape, and the saved Split Keyboard setting and split-or-joined choice (`KeyboardSplitState`), and saving a split or join the two-finger gesture asks for, with the light interaction haptic a change of typing language plays, before the UI updates with the gesture to follow.
- `KeyVox Keyboard/App/KeyboardViewController+Swipe.swift`
  - Swipe typing: turns the key grid's swiping on where the field's typing traits allow it and the keyboard is not split, plays a letter key's press haptic when a swipe ends, ends a typed word in progress as space would while leaving a word just swiped in as it is, hands a swipe's path and the shift state to the prediction coordinator, and inserts the decoded word through the typing session; deletes the word just swiped in whole for a press of delete right after the swipe, keeping the space before it, and ends that once any other key, swipe, or the microphone comes first; hands over a swipe still being decoded before any key, suggestion, or held-delete word deletion acts.
- `KeyVox Keyboard/App/KeyboardViewController+Typing.swift`
  - Letter-page typing: field preparation, opening layout, shift and caps-lock handling, word-boundary autocorrection, picked-word spacing, suggestion taps and long-press forgetting, contested taps near letter keys, held-delete word deletion, return to letters after symbols, and personal, learned, and emoji vocabulary hand-off to the prediction coordinator.
- `KeyVox Keyboard/App/KeyboardViewController+TypingLanguage.swift`
  - Adopts the user's typing languages each time the keyboard appears and its host becomes active, letting a swipe across the space bar switch them while there are more than one and writing the code of the language it types in on the space bar while there are more than one, or none with one; `switchTypingLanguage(by:)` switches on a swipe with a light haptic, the keys turning over in a wave that goes the way the finger swiped, and writes the new language's code on the space bar; and `applyTypingLanguage()`, the one place a change of language reaches the keyboard: it drops a swipe being decoded, hands the prediction coordinator the new language with that language's typing memory and learned words, shows the letter page in its layout with the key flip, and, once the field may be read, starts its typing over.
- `KeyVox Keyboard/App/KeyboardViewController+Emoji.swift`
  - Emoji page binding, opening and closing, typing an emoji with the character-key haptic, recording Frequently Used and skin-tone choices, the page's delete repeat, and the suggestion-bar emoji for a word, offered once the saved Frequently Used ranking holds a typed emoji.
- `KeyVox Keyboard/App/KeyboardViewController+Clips.swift`
  - The Clips button and its drawer: a tap opens or closes the drawer, loading the starred clips and Scratch from `KeyboardStarredClipsStore` each time it opens and again when the host app comes back to the front; a tap on a tile types its text exactly as saved with the character-key haptic and closes the drawer, and a tile with no text changes nothing and plays the medium haptic; a long press on the button types the first starred clip with the success haptic, or with none starred changes nothing and plays the medium haptic; a reorder in the drawer is handed to the store, with the character-key haptic each time the place a lifted clip would land on changes; the drawer closes at once when the keyboard goes away.
- `KeyVox Keyboard/App/KeyboardViewController+EmojiSearch.swift`
  - Emoji search binding, start and end, routing typed characters, space, delete, and done into the search text, held-delete word deletion inside the search, and results that fall back to the Frequently Used emoji before anything is typed.
- `KeyVox Keyboard/Core/KeyboardDictationModelStatus.swift`
  - Resolves the active provider's App Group artifacts into ready, not-installed, or repair-required state for keyboard warning presentation.
  - Keeps lightweight extension-side artifact inspection separate from containing-app install, validation, and repair ownership.
- `KeyVox Keyboard/Core/KeyboardInstalledModels.swift`
  - Caches the dictation availability the toolbar depends on and the Speak voice readiness that decides whether a Speak tap plays or opens KeyVox Speak setup; the controller rechecks it when the keyboard appears and when the extension host becomes active instead of inspecting disk on every UI update.
- `KeyVox Keyboard/Core/KeyboardOpeningLayout.swift`
  - Resolves the page and keys mode a field opens on: the full-size number pad in a numbers-only field on a display that shows it (`KeyboardDisplay.showsNumberPad`), otherwise full letter keys, or the number page in the user's Compact Keys mode when the field or Open on 123 prefers numbers.
- `KeyVox Keyboard/Core/KeyboardFieldKeys.swift`
  - Maps the focused field's keyboard type and return key type to its bottom row (standard, web address, web search, email, or post), its `KeyboardReturnKeyStyle`, and its number pad, and decides which pages show the field's bottom row; the web ending key's text comes from `KeyboardWebEndings`.
- `KeyVox Keyboard/Core/KeyboardWebEndings.swift`
  - The web endings the web ending key types and offers for the device's region and languages and the keyboard's typing languages, from the package's `WebEndings`, worked out again when any of them changes.
- `KeyVox Keyboard/Core/KeyboardFieldBottomRowKeys.swift`
  - The keys each field bottom row shows in place of the standard row's space bar and return key.
- `KeyVox Keyboard/Core/KeyboardNumberPadGeometry.swift`
  - How wide the number pad's keys reach: across the key grid upright, and in landscape the screen's width less `KeyboardStyle.numberPadLandscapeScreenSideInset` at each side, never wider than the key grid and across it where the screen leaves no width, as the system's number pad leaves on iPhone and iPhone Duo folded and open; the pad sits centered in the key grid, which the system centers on the screen.
- `KeyVox Keyboard/Core/KeyboardNumberPadLayout.swift`
  - The number pad's rows: digits with a phone keypad's letters, and a bottom row of the globe where the keyboard shows it, the decimal separator in a decimal field, zero, and delete.
- `KeyVox Keyboard/Core/KeyboardReturnKeyStyle.swift`
  - The return key's symbol, blue action look, and accessibility label for each return key type.
- `KeyVox Keyboard/App/KeyboardContainingAppLauncher.swift`
  - Responder-chain URL launcher used by the extension whenever it needs to wake the containing app for cold dictation or copied-text playback handoff.
- `KeyVox Keyboard/App/KeyboardViewController+PresentationLifecycle.swift`
  - Presentation-tree creation, per-presentation binding, teardown, and extension-host lifecycle observation.
  - Pauses the active presentation during host backgrounding, refreshes it on host foregrounding, and tears the tree down only for real dismissal and globe-key presentation swaps.
  - Keeps the keyboard view hierarchy disposable across globe-key presentation swaps.
  - Binds and unbinds key-grid callbacks, letter-key and space bar geometry for predictions, suggestion-bar taps and long presses, the rescued dictation offer, the emoji page, the emoji search, and the audio indicator's attachment to the logo bar with the presentation tree; on host foregrounding it also adopts any typing-memory reset and rechecks installed models.
- `KeyVox Keyboard/App/KeyboardViewController+Debug.swift`
  - Debug-only presentation lifecycle counters and controller test hooks.
- `KeyVox Keyboard/Core/Dictation/DictationChange/KeyboardDictationChangeController.swift`
  - Keyboard-local artifact-scoped changer facade for the latest untouched KeyVox dictation insertion.
  - Owns the display-facing state surface, injected collaborators, and current session reference used by the split dictation-change files.
- `KeyVox Keyboard/Core/Dictation/DictationChange/KeyboardDictationChangeController+Actions.swift`
  - Owns long-press action entry points for Vibes, Paragraphs, Lists, and Caps Lock on the latest untouched insertion.
- `KeyVox Keyboard/Core/Dictation/DictationChange/KeyboardDictationChangeController+Session.swift`
  - Builds the latest untouched insertion session from `KeyboardTextInsertionResult` plus the app-published latest dictation artifact, retaining the artifact's provider-reported language when available.
  - Binds the session to the published utterance ID; until the matching artifact is readable it records the inserted text under the delivered style, and later actions refresh the session from the artifact once it arrives.
- `KeyVox Keyboard/Core/Dictation/DictationChange/KeyboardDictationChangeController+Variants.swift`
  - Resolves artifact/session state, cached rendered variants, Vibes replacement text, Caps display text, and shared debug/preparation helpers for dictation-change actions.
- `KeyVox Keyboard/Core/Dictation/DictationChange/KeyboardDictationChangeSession.swift`
  - Session, language context, artifact identity and load state, rendered-variant key, and display-source value types for the latest untouched dictation insertion.
- `KeyVox Keyboard/Core/Dictation/DictationChange/KeyboardDictationChangeArtifactStore.swift`
  - Lightweight keyboard-side reader for the app-published latest dictation artifact in App Group defaults; returns the artifact only when its ID matches the requested utterance.
- `KeyVox Keyboard/Core/Dictation/AudioIndicatorDriver.swift`
  - Drives the logo indicator from the shared live meter through an update link attached to the logo bar view, so frames come from the screen the keyboard is on and only while it shows; disables the link whenever neither a listening, processing, or speaking phase nor speech-playback progress needs new frames.
- `KeyVox Keyboard/Core/Dictation/KeyboardLocalStyleRewriteTextTransformer.swift`
  - Keyboard-side style rewrite transport that writes the base text, style, and saved dictation language into a `KeyVoxStyleRewriteIPCRequest` and returns package-shaped transform results: through the containing app (`app-ipc`) while its session is running, otherwise through the Transcription AU extension (`transcription-au`).
  - Keeps local rewrite model execution out of the extension.
- `KeyVox Keyboard/Core/Dictation/KeyboardDictationController.swift`
  - Owns the keyboard-side recording request lifecycle, including warm Darwin signaling, a dictation made in the keyboard when the app is neither warm nor in front, cold URL handoff, a generic two-second start-failure state, and the no-response fallback.
  - Prepares a dictation made in the keyboard when the keyboard appears with Full Access.
  - Records the dictation in the keyboard when a warm app does not take it, as when the app was closed moments before the tap.
  - While the app is in front, hands the tap to the app and shows waiting until the app reports the recording started, with no grace period, and never records the dictation in the keyboard.
  - When the host app leaves the front or the keyboard is dismissed, finishes a dictation made in the keyboard that is recording or being transcribed in the background, and cancels one still starting.
  - Shows the start-failure state when a dictation made in the keyboard cannot start recording because a call holds the microphone or does not start in time, falls back to the cold URL handoff when it fails any other way, and ignores shared-state sync while one is active.
  - Consumes containing-app startup results from shared state so app-reported recorder failures remain observable across the temporary app handoff.
  - Keyboard-local state machine for shared recording state and app launch handoff.
- `../Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationDeterministicState.swift`
  - Shared paragraph/list state value used by both keyboard long-press changes and Mac trigger-key changes.
- `../Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationDeterministicVariantResolver.swift`
  - Selects the target paragraph/list state and the saved or cached source variant without owning presentation or replacement.
- `../Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationDeterministicTextFormatter.swift`
  - Owns paragraph collapse, ordered-list line preservation, and post-rewrite layout adjustment shared across clients.
- `KeyVox Keyboard/Core/Transport/KeyboardTTSController.swift`
  - Keyboard-local copied-text playback transport owner that stages TTS requests and reacts to shared TTS state.
- `KeyVox Keyboard/Core/Feedback/KeyboardInteractionHaptics.swift`
  - Keyboard-owned interaction haptic coordinator that respects the extension’s local haptics preference.
- `KeyVox Keyboard/Core/Dictation/Standalone/KeyboardStandaloneDictating.swift`
  - The seam through which `KeyboardDictationController` prepares, starts, stops, finishes in the background, cancels, and deactivates a dictation made without the containing app.
- `KeyVox Keyboard/Core/Dictation/Standalone/KeyboardStandaloneDictation.swift`
  - Coordinates one such dictation: prepares the capture page and the extension when the keyboard appears, starts the microphone capture and the extension together, forwards audio, keeps the latest live meter for the indicator, has a recording that a call or other audio cut off transcribed, and reports the transcript, no speech, a failure to start recording, or a failure.
  - Finishes a recording, or one being transcribed, in the background when its keyboard goes away, keeping itself alive until the extension's transcript arrives, saving the transcript to `KeyboardRescuedDictationStore`, and letting the extension go afterward if the keyboard was dismissed meanwhile, freeing its shared models only when no other keyboard has its dictation prepared.
- `KeyVox Keyboard/Core/Dictation/KeyboardRescuedDictationStore.swift`
  - Keeps a rescued dictation's transcript, with its published artifact ID and style, in the keyboard's own defaults and announces each change, so whichever keyboard view controller is up can offer it.
- `KeyVox Keyboard/Core/Dictation/Standalone/KeyboardMicrophoneCapture.swift`
  - Records the microphone through a web view with nothing to see and hands over mono Float32 audio; can load its page ahead of a capture without asking for the microphone; reports a call holding the microphone at start, interruptions, and page, capture, and web content process failures.
- `KeyVox Keyboard/Core/Dictation/Standalone/KeyboardMicrophoneSelection.swift`
  - Picks the microphone each capture asks for from the containing app's Prefer Built-In Microphone setting, and keeps the built-in microphone's WebKit ID from the microphones a page lists after it has recorded.
- `KeyVox Keyboard/Core/Dictation/Standalone/KeyboardMicrophoneCaptureSchemeHandler.swift`
  - Serves the capture page from the keyboard's bundle under a custom scheme.
- `KeyVox Keyboard/Core/Dictation/Standalone/MicrophoneCapture.html`
  - The page that captures the microphone and posts its audio to the keyboard.
- `KeyVox Keyboard/Core/Dictation/Standalone/KeyboardTranscriptionAUClient.swift`
  - Hosts the Transcription AU extension out of process, can start it ahead of a dictation, and exchanges `TranscriptionAUContract` messages with it on its own queue, reporting back on the main queue. Capture chunks given while the queue is still busy with earlier audio or a command, such as one waiting for the extension's answer, join one batch sent in the next message, each chunk kept whole, so a slow extension leaves one growing message waiting rather than a queued message for every chunk; any other command closes the batch, keeping audio and commands in order. A cancel or disconnect stops a wait for a transcript instead of queueing behind it. The keyboard's dictation and its restyles share one client, and a cancel or disconnect also stops a wait for a restyle.
- `KeyVox Keyboard/Core/Transport/KeyVoxIPCLiveMeterSignalState+AudioIndicator.swift`
  - Maps the shared live-meter signal state to the indicator's signal state.
- `KeyVox Keyboard/InfoPlist.xcstrings`
  - The keyboard's localized microphone usage description.
- `KeyVox Keyboard/Core/Transport/KeyboardIPCManager.swift`
  - Extension-side App Group/Darwin client plus stale shared-state reconciliation; reads a dictation's result only from a transcription published since the dictation started.
  - Preserves fresh recording/transcribing state across short heartbeat gaps, but treats a cold state with an expired or missing recording timestamp as stale.
- `KeyVox Keyboard/Core/Settings/KeyboardAppSettingsStore.swift`
  - Keyboard-local App Group settings bridge for controls that mirror containing-app settings.
  - Reads the toolbar layout the containing app saved (`toolbarLayout`) through `KeyboardToolbarLayoutStorage`.
  - Reads and writes the shared selected Vibe, paragraph, and list-formatting defaults, derives Vibe display text from `StyleRewriteStyle`, evaluates trial access using the shared Vibes trial duration policy, forces the resolved Vibe to `None` when access or Vibes AI install readiness is missing, and posts shared Darwin notifications so the containing app can refresh visible settings.
  - Reads and writes the device-local `KeyVox.AutoCapitalizationEnabled` and `KeyVox.AutoCorrectionEnabled` defaults for their optional toolbar toggle buttons and posts their shared Darwin notifications so the containing app refreshes its Keyboard settings UI.
  - Reads Compact Keys availability and persists the active full/compact mode independently; availability defaults on while active mode defaults full.
  - Reads the typeface the user chose for pages in the app (`pageFont`, from `KeyVox.App.SpeakReaderFont`), which the Clips drawer shows the user's words in.
  - Reads the Split Keyboard setting, defaulting on, and reads and writes whether the keyboard is split, defaulting split.
  - Reads the other shared keyboard typing settings and the left-handed number pad setting with the same defaults the containing app uses; the keyboard never writes them.
  - Reads the shared Prefer Built-In Microphone setting with the containing app's default for dictation made in the keyboard; the keyboard never writes it.
  - Reads the saved keyboard theme through `KeyboardThemeID` and the containing app's onboarding-completion flag.
- `KeyVox Keyboard/Core/Input/KeyboardCompactKeysHoldController.swift`
  - Owns the cancellable half-second `#+=` hold gesture that requests compact-mode activation without turning the eventual touch-up into a normal symbol-page keypress.
- `KeyVox Keyboard/Core/Input/KeyboardTextInputController.swift`
  - Host-app text insertion, key dispatch, double-space period behavior, cursor movement, and document-proxy execution of adjacent punctuation replacement after selected-text insertion.
  - Every edit the keyboard makes goes through it and calls its `willEdit` hook before reading or changing the text and its `didEdit` hook once done, which the controller uses to hand over a pending swipe first and record where a swiped word would go afterwards.
  - Captures the first character after the insertion or selected span once, then applies shared terminal-punctuation and trailing-separator composition before inserting the finalized text.
  - Applies typing-session `TextEdit` values by deleting and retyping only the changed end of the replaced text, deletes whole words for a held delete key, types smart quotes unless a character was picked from a held key's popup, gates the double-space period on the period-shortcut setting and an empty selection, and switches between the letter, number, and alternate symbol pages.
  - In a field that deletes smartly, deletes a selection by typing a space over it and deleting that space, then removes the neighboring space, if any, that `KeyboardSmartDeletion` names, so the text read around the cursor stays in step with the field.
- `KeyVox Keyboard/Core/Input/KeyboardLetterCaseController.swift`
  - Owns the letter page's shift state: a tap shifts the next letter, a quick second tap locks caps when allowed, and the field's auto-capitalization type decides when the keyboard shifts by itself.
  - Shifts at sentence starts, as the typing language's `startsSentence(after:)` reads the full text before the cursor, so Spanish "¿" and "¡" typed where a sentence starts keep the shift, for both sentence and every-letter fields, and skips attachment placeholders in that text.
- `KeyVox Keyboard/Core/Input/KeyboardSmartDeletion.swift`
  - Decides which plain space, before or after a deleted selection, a smart-deleting field removes with it, from the bundled `smart_delete_before_word_characters.txt` and `smart_delete_after_word_characters.txt` character lists.
- `KeyVox Keyboard/Core/Input/KeyboardSymbolPageReturnTracker.swift`
  - Returns to the letter page right after a character that belongs inside words (as the typing language's `TypingTextRules.isWordCharacter` defines it) is typed on a symbol page, or on the space that follows any other symbol-page character.
- `KeyVox Keyboard/Core/Input/KeyboardHeldKeyController.swift`
  - Times a finger on a key that offers held-key characters, opens the popup through the typing language's `HeldKeyCharacters`, read again when the language changes, follows the finger across its cells, and reports whether the touch chose a character, closed the popup, or never opened it; in the web endings popup the selection follows the finger's movement from where it was when the popup opened.
- `KeyVox Keyboard/Core/Input/KeyboardDeleteRepeatSchedule.swift`
  - Single source of truth for the held delete key's repeat timing and its switch from single characters to whole words; `KeyboardDeleteRepeatController` in `KeyboardSpecialKeyInteractionSupport.swift` runs it.
- `KeyVox Keyboard/Core/Input/KeyboardDocumentIdentifier.swift`
  - Reads the host's identifier for the focused field's document through Objective-C, so a host that hands over none reads as nil instead of stopping the keyboard, as reading it as a Swift `UUID` does.
- `KeyVox Keyboard/Core/Input/KeyboardWordDeletion.swift`
  - Measures how many characters a number of whole words takes at the end of the text, each word with its trailing whitespace and attached punctuation.
- `KeyVox Keyboard/Core/Input/KeyboardKeyActivation.swift`
  - Value types for a typed key with its location, key frame, timestamp, repeat flag, and held-key-choice flag, plus the letter-key geometry reported for predictions.
- `KeyVox Keyboard/Core/Input/KeyboardTouchRouterGestureRecognizer.swift`
  - Forwards every raw key-grid touch for any number of fingers without delaying or cancelling it, so the grid can follow overlapping taps itself.
- `KeyVox Keyboard/Core/Feedback/KeyboardTextInputHapticPlayer.swift` and `KeyboardTextInputHapticPattern.swift`
  - Core Haptics player and pattern for the tap felt on letter and character keys, held-key popups, and emoji; the engine runs on its own queue and stops after an idle delay.
- `KeyVox Keyboard/Core/Input/KeyboardCursorTrackpadSupport.swift`
  - Velocity-sensitive cursor-trackpad delta handling used by the space-bar trackpad interaction.
- `KeyVox Keyboard/Core/Input/KeyboardSpaceLanguageSlide.swift`
  - Decides whether a finger lifting off the space bar swiped across it to switch the typing language: sideways at least half the space bar's own width, more sideways than up or down, and never once the cursor trackpad took it; right is the next language, left the previous.
- `KeyVox Keyboard/Core/Input/KeyboardSplitGesture.swift`
  - Two fingers splitting (spreading) or joining (pinching) the keyboard, with where each half's finger began and how far it was dragged, so the keys can follow it.
- `KeyVox Keyboard/Core/Input/KeyboardSplitGestureDetector.swift`
  - Tells the split gesture from two thumbs typing: watches two fingers only when the second lands within 0.3 seconds of the first, and makes the gesture once both move sideways in opposite directions, more sideways than up or down, each at least 0.3 key pitches, and the space between them changes by at least 0.9; says the fingers have started the gesture once each has moved 0.1 pitches that way, until the watch ends; a third finger or a lift ends the watch, and nothing is watched after the gesture until every finger lifts.
- `KeyVox Keyboard/Core/Text/KeyboardInsertionSpacingCoordinator.swift`
  - Converts the iOS preceding-text snapshot into shared composition context and delegates leading-spacing policy to `KeyVoxTextComposition`.
- `KeyVox Keyboard/Core/Text/KeyboardInsertionCapitalizationCoordinator.swift`
  - Converts the iOS preceding-text snapshot into shared composition context, supplies keyboard casing-preservation decisions, and delegates leading-capitalization policy to `KeyVoxTextComposition`.
- `Packages/KeyVoxTextComposition/Sources/KeyVoxTextComposition/`
  - Owns deterministic capitalization, leading spacing, quote classification, sentence-boundary, adjacent terminal-punctuation, and trailing-separator rules without depending on `UITextDocumentProxy` or insertion transport.
  - `TextCompositionPolicy.composeForInsertion` returns one `TextCompositionResult` containing finalized text plus any required following-code-point deletion, keeping the mutation decision separate from document-proxy execution.
  - `LeadingDateCapitalizationPolicy` uses `CalendarDatePrefixDetector` to preserve calendar-date capitalization, while `URLShapeDetector` uses syntax-based link-prefix recognition without a language-specific domain list.
  - `TerminalPunctuationCompositionPolicy` preserves supported non-quote following punctuation by stripping an incoming model period, deduplicates a matching incoming question or exclamation mark, and signals when a differing incoming question or exclamation mark must replace the following punctuation.
  - `TrailingSeparatorCompositionPolicy` appends one space when finalized dictation would otherwise run directly into a following letter, number, or emoji; it leaves existing trailing whitespace and punctuation/symbol boundaries unchanged.
  - `TextCompositionCharacterClassifier` keeps the shared emoji classification used by both leading- and trailing-separator decisions in one package-owned implementation.
- `KeyVox Keyboard/Core/KeyboardModelAvailability.swift`
  - Lightweight rooted-install gate used by the extension toolbar for Whisper, Parakeet, PocketTTS, and local Vibes AI availability; it counts only the Speak voices it lists as supported.
- `KeyVox Keyboard/Core/KeyboardKeyFlipWave.swift`
  - The timing and direction of the key flip. For a change of typing language: how long the wave takes to cross the keys, how long a key takes to turn edge-on and the new one to turn in, which way the wave goes, the lag of lower rows, when the key at a given place leaves and the one in its place arrives, its top-over-bottom turn, and the crossfade's length with Reduce Motion.
  - For the keyboard splitting or joining: its slower pace, a wave that spreads from where a finger began along the way it was dragged and turns the keys the way it moved, leaning no more than 35° (`Sweep`), and, with Reduce Motion, the fade out, empty keyboard, and fade in measured from the system's split keyboard (`splitFadeThrough`).
  - For a drawer beneath the keys: the side-over-side turn (`drawerAxis`), how long a wave takes whose keys only turn away or only turn in (`turnAwayDuration`, `turnInDuration`), how long the wave takes to reach a key as a share of its spread (`delay`), and when a key turns in where none turned away first (`turnInTiming`).
- `KeyVox Keyboard/Core/KeyboardLayoutGeometry.swift`
  - Row-geometry helper for keyboard-specific sizing rules that should not live in `KeyboardRootView` or `KeyboardKeyGridView`.
  - Owns the letter page's letter rows that are not equal keys across (`LetterRowLayout`: each key, inset, and extra gap as many letter keys wide as `KeyboardLetterRows` says, a letter key being the grid's width split among the layout's width in letter keys), the symbol pages' third row, and the bottom row's live widths, including the landscape side-key span, the paired page and emoji keys, the emoji search's three-key row, the globe row, and each field bottom row's split of the space bar's and return key's places, all driven from the measured key grid, plus the number pad's bottom row in its three columns across the pad's width from `KeyboardNumberPadGeometry`, with key widths one priority below required so a resize never forces Auto Layout to break key constraints.
  - Exposes the letter rows' sizes, the third row's widths, and the bottom row's trailing key count for the split keyboard's row plans; `SplitRowLayout` lives in `Split/KeyboardSplitRowLayout.swift`.
- `KeyVox Keyboard/Core/KeyboardLetterRows.swift`
  - The letter page's letter rows drawn from the typing language's letter layout, rebuilt when the layout changes (`current`): the layout's keys at Apple's widths in letter keys and its padding left as an inset at a row's edge or a gap between keys, except that in a layout whose shift and delete fill the padding beside them (`shiftAndDeleteFillPadding`) they take it in and reach the row's letters, and whether a row is equal keys across; each row also keeps the layout's own keys and padding for the split keyboard (`splitItems`).
- `KeyVox Keyboard/Core/Split/KeyboardSplitState.swift`
  - Whether the keyboard can split where it is, and whether it is split: only on an open foldable's inner display in landscape while the Split Keyboard setting is on, and never on the emoji page or in the emoji search.
- `KeyVox Keyboard/Core/Split/KeyboardSplitGeometry.swift`
  - The split rule and the system's measured split: the halves keep the outer edges, a row's units narrow so both halves fit beside the empty middle, each key goes to the half its center lies in, and a key centered on the middle shows in both; also the number and symbol pages' third row in units, the toolbar's middle gap, and the split number pad's width, all scaled to the key grid.
- `KeyVox Keyboard/Core/Split/KeyboardSplitBottomRowGeometry.swift`
  - The split bottom row for every kind of field, from the system's measured row: the page key, globe, and emoji key before a space bar in the left half, and a second space bar, the field's keys, and return in the right; the place of a key the row lacks, the system's dictation key among them, goes to the space bar of its half, or to the dot in a web address field.
- `KeyVox Keyboard/Core/Split/KeyboardSplitRowPlan.swift`
  - One row of a page that may split, as letters, equal keys, the number and symbol pages' third row, or the bottom row, and where its keys lie joined, as on a page that never splits, and split, with which keys show in both halves.
- `KeyVox Keyboard/Core/Split/KeyboardSplitRowLayout.swift`
  - `KeyboardLayoutGeometry.SplitRowLayout`: lays out one row from its plan, joined or split, through key widths, the gaps between keys, and the row's margins, and places the second copies of keys shown in both halves, which lie on the key they copy until the keyboard splits.
- `KeyVox Keyboard/Core/Split/KeyboardKeyRowSpans.swift`
  - Where each key of a row lies across the key grid, with the second copies the split shows.
- `KeyVox Keyboard/Core/KeyboardKeysMode.swift`
  - Resolves full versus compact presentation from availability and persisted active state.
  - Takes the 286-point full or 174-point compact portrait height from `KeyboardStyle`, changes it by however much shorter or taller the keys are in landscape or on iPad, takes the toolbar's row (`KeyboardStyle.toolbarRowHeight`) off when told the row is not kept, and owns visible row count, per-orientation and per-display key height, row spacing, the top row's toolbar button height, and derived key-grid height, each scaled by `KeyboardDisplayZoom`'s size scale; under Display Zoom the height around the keys shrinks by the same scale.
- `KeyVox Keyboard/Core/KeyboardDisplay.swift`
  - Resolves the display the keyboard is on: standard (an iPhone display or an iPad's floating keyboard), an open foldable's inner display, or a full-width iPad keyboard, and whether a numbers-only field shows the number pad there: everywhere but the full-width iPad keyboard.
- `KeyVox Keyboard/Core/KeyboardDisplayZoom.swift`
  - Reads how much Display Zoom enlarges the keyboard as the screen's own pixels per point without Display Zoom over its `nativeScale`: without Display Zoom that is its drawing `scale`, except on the iPhone 12 mini's and 13 mini's 1080-by-2340-pixel screen, which draws 375 points across at 3x and shrinks that to fit. The result is the factor the keyboard's height, key heights, row spacing, the toolbar's row and the padding around it, the logo bar's diameter, the toolbar buttons' icons, and the emoji page, search, and pickers are multiplied by so they take the same part of the screen as with Display Zoom off.
- `KeyVox Keyboard/Core/KeyboardFoldableDisplay.swift`
  - Treats a display regular in both width and height as an open foldable's inner display, partially or fully open, because keyboard extensions do not receive hinge updates.
- `KeyVox Keyboard/Core/KeyboardAccentKeyLabel.swift`
  - What the accent key shows (`KeyboardAccentKeyLabel`), and the key model showing it, which the key grid's pages apply beside the letter case.
- `KeyVox Keyboard/Core/KeyboardScreenShape.swift`
  - Decides landscape from whether the keyboard's scene is wider than it is tall rather than from the interface orientation.
- `KeyVox Keyboard/Core/KeyboardSuggestionTitlePlacement.swift`
  - Where a suggestion word too long for its slot sits, as on Apple's keyboard: its end against the slot's trailing inset and its beginning past the slot's leading edge, and where its fade out toward that edge starts and ends; a word that fits gets no placement.
- `KeyVox Keyboard/Core/KeyboardSymbolLayout.swift`
  - Defines the letter page (its letter rows from `KeyboardLetterRows`), the number and alternate symbol pages, and the number pad page, whether a page shows the toolbar (`showsToolbar`, every page but the number pad) and keeps the toolbar's row (`keepsToolbarRow`, also while the emoji page or search is open), the key kinds, whether a key edits the text, and their titles, symbols, and accessibility labels, the Compact Keys rows, the emoji search's bottom row, the field's bottom row and return key look, and the bottom-row variants without the emoji key or with the globe key.
- `KeyVox Keyboard/Core/KeyboardToolbarSlotPlan.swift`
  - Which of the ten top-row slots each toolbar button takes for the user's toolbar layout: each one-space accessory button's slot, the two slots Vibes spans, the microphone's style and leading and trailing slots (equal for one-space styles), and the slot Settings and Cancel share; a button off the toolbar has none.
- `KeyVox Keyboard/Core/KeyboardTopRowAccessoryLayout.swift`
  - Owns top-row accessory alignment driven from the measured key grid, putting each button over the slots `KeyboardToolbarSlotPlan` gives it.
  - Keeps the Settings slot stable by showing Settings while idle and the existing Cancel control while recording, transcribing, or playing speech.
  - In the default layout, aligns Speak over `2`, Dictionary over `3`, Paragraphs over `4`, Lists over `5`, Caps Lock over `6`, the two-key-wide Vibes key across `7` and `8`, and the logo bar over the far-right `9`/`0` area; a customized layout puts each button, Auto-Capitalization, Auto-Correction, Clips, and the logo bar included, over its own slots.
  - Without the Vibes feature available, or with Vibes off the toolbar, hides the Vibes key while every other top-row accessory keeps its own slots. Missing local Vibes AI readiness gates cycling but does not hide the key.
  - Gives portrait single-key accessories a height that resolves in Auto Layout to the smaller of the reference key's width and the standard button size, so the height never depends on a width read before the key grid lays out.
  - In Large Circle, centers the logo bar across its two slots at its portrait or landscape diameter shrunk by the Display Zoom size scale, as the keys shrink; in Small Circle and Square, constrains it over its one slot to match a single-key toolbar button's width and height.
- `KeyVox Keyboard/Views/KeyboardRootView.swift`
  - Stable keyboard chrome and key grid.
  - Hosts the branded toolbar row and the shared warning overlay for dictation model, Full Access, and microphone permission warnings.
  - Shows the toolbar buttons the user's toolbar layout holds, each over its own slots, and hides the ones that are off the toolbar.
  - On the number pad, hides the toolbar and moves its row above the keyboard's top, out of sight, so the keys take its place, unless the emoji page or search is open, whose field keeps the row's place.
  - Holds the Clips button, lit while the drawer is open, and the Clips drawer view beneath the keys' stack, over the key grid's frame, handing it the touches the stack would take while it is open.
- `KeyVox Keyboard/Views/KeyboardRootView+ClipsDrawer.swift`
  - Opens and closes the Clips drawer: turns the keys away to show it and back over it (`KeyboardKeyGridView+DrawerFlip`) while `KeyboardDrawerWaveReveal` shows the drawer where the wave has passed, the opening wave starting on the side of the toolbar the Clips button is on (`KeyboardToolbarLayout.isInRightHalf`) and the closing wave running the opposite way, back to that side, and changes them over at once when the keyboard is off screen or its keys cannot flip.
  - Shows the suggestion bar in place of the toolbar accessories on the full keyboard's letter page while predictions are offered, and on any page with the toolbar, Compact Keys included, while a rescued dictation is offered, when no cancel control is showing, spanning from the keyboard edge to the logo control on whichever side of it has more slots.
  - Hosts the emoji page over the key grid's place, the emoji search field in the toolbar's place, and the search results above the keys while searching.
  - Sends touches in the keyboard's outer padding to the key grid so they type the nearest key.
  - Splits or joins the keys, the toolbar, and the suggestion bar as the split state says, flipping them after the fingers when two fingers made the change and at once otherwise; while split, keeps the suggestion bar beside the mic, 4.5 of the split's slots wide.
  - Invalidates layout whenever branded-toolbar Vibes visibility changes so returning from a warning mode restores measured top-row spacing.
  - Shows Speak with the other toolbar accessories whether or not a Speak voice is installed, and keeps Settings, Dictionary, and Speak disabled until onboarding is complete.
  - Applies the display's row spacing, key-grid height, and top-row toolbar button height from `KeyboardKeysMode`, scaled by the Display Zoom it is given, and shrinks the toolbar's row, the space under it, the top and bottom padding, the emoji search's field and results and the gaps around them, and the toolbar buttons' icons by the same zoom, handing the zoom's size scale to the emoji page, search field, search results, and key grid.
- `KeyVox Keyboard/Views/Components/KeyboardSpeakButton.swift`
  - Keyboard speak control used for copied-text playback transport in the top-row accessory area.
  - Shows the Speak mark from the app's shared `speak-mark` asset, rasterized and tinted to the key's label color before display the way the Vibes key draws its logo, and redrawn only when its pixel size or color changes.
- `KeyVox Keyboard/Views/Components/KeyboardVibesButton.swift`
  - Keyboard Vibes selector key used in the top-row accessory area.
  - Displays the selected/current Vibe label and the active/editable status tint for the latest insertion while following the normal key palette/pressed outline behavior.
  - When the key is too narrow for the label at its smallest allowed size (for example under Display Zoom), hides the None icon first and then narrows the side insets.
- `KeyVox Keyboard/Views/Components/KeyboardSettingsToggleButton.swift`
  - Reusable top-row settings icon key for keyboard controls backed by containing-app settings or containing-app shortcuts.
  - Uses normal key styling and indicates enabled state through icon tint instead of a permanently pressed visual state.
  - Shows an SF Symbol or, for a button with a mark of its own, an asset image at a set size (`assetIcon`), rasterized and tinted to the symbol's color before display the way the Speak key draws its mark, and redrawn only when its pixel size or color changes.
- `KeyVox Keyboard/Views/Components/KeyboardLogoBarView.swift`
  - Proprietary keyboard logo-bar rendering and animation surface protected by the KeyVox branding license, drawing the microphone in its chosen `KeyboardToolbarMicrophoneStyle` (circle or key-cornered rounded square, with speaking progress sweeping clockwise from 12 o'clock).
  - Intentionally limited to visual drawing, layout, and animation behavior only.
- `KeyVox Keyboard/Core/Transport/KeyboardTransportDisplayState.swift`
  - Non-visual keyboard logo transport state, accessibility labels, and playback/dictation presentation inputs kept separate from the proprietary logo-bar rendering file.
- `KeyVox Keyboard/Views/Components/KeyboardKeyGridView.swift`
  - Shows the page for the current layout through cached `KeyboardKeyGridPage` instances, the letter pages kept only for the letter layout the keyboard types in, those of the layout before let go once its keys have turned over, and every other page shared by all layouts, shows the letter page in the layout the keyboard types in now, the keys on screen turning over into it through `KeyboardKeyFlipTransition`, and reports its key frames again (`showCurrentLetterLayout(flipDirection:)`), applies the letter case, the current row spacing, the Display Zoom's size scale, and the language code on the space bar (`languageCode`) to the page showing and every page shown after it, reports letter-key frames for predictions, resolves a touch to the containing key or the nearest key within its hit slop, greys out a return key the field has not turned on yet, and exposes the key, held-key, delete, globe, touch-down, swipe, and split gesture callbacks; holds the swipe gate, the letter key pitch it measures in, and the swipe trail above the keys.
  - Holds the split state, the split gesture detector, and the characters held back while two fingers may be making it; builds pages to split where the keyboard may, places the split number pad by the left-handed number pad setting, shows the language code on the right space bar while split, skips hidden second copies when resolving a touch, and reports each letter's frame once, beside the frame of every space bar showing, the split's second one included.
- `KeyVox Keyboard/Views/Components/KeyboardKeyGridView+Touches.swift`
  - Multi-finger key handling: each finger is followed separately, characters type on lift or as soon as another finger lands, delete repeats while held, a held space bar becomes the cursor trackpad, a finger sliding sideways across the space bar switches the typing language in place of typing a space while the keyboard has more than one and the emoji search is closed, holding `#+=` requests Compact Keys, holding a key with held-key characters opens its popup, and the globe's touches go to the system input-mode list; where the keyboard may split, two fingers spreading apart or pinching together split or join it and type nothing.
- `KeyVox Keyboard/Views/Components/KeyboardKeyGridView+Split.swift`
  - The split keyboard on the key grid: lays the page out split or joined, sets the toolbar slots' middle gap, reports a tap on a key's second copy as a tap on the first, and follows fingers for the split gesture, holding back the character a second finger's landing would type for the first until the fingers show whether they are typing, and dropping it once they split or join the keyboard; a finger landing on delete is never watched, and Compact Keys opening ends the watch; takes the key bubbles away, and keeps bubbles and held keys' popups from showing, once the fingers have started the gesture, and lets every key go, no longer looking pressed, once they make it.
- `KeyVox Keyboard/Views/Components/KeyboardKeyGridView+SplitFlip.swift`
  - Flips the keys and the toolbar views above them into their split or joined places, each half after its finger's drag, or fades them through an empty keyboard with Reduce Motion.
- `KeyVox Keyboard/Views/Components/KeyboardKeyGridView+DrawerFlip.swift`
  - Turns the keys away in a wave to show a drawer beneath them and turns them back over it, each key about its upright middle, through `KeyboardKeyFlipTransition` on `KeyboardKeyFlipWave`'s drawer timing; the keys take no touches from the moment they start to turn away until they start to turn back.
- `KeyVox Keyboard/Views/Components/KeyboardKeyGridView+Swipe.swift`
  - Swipe typing on the key grid: follows an eligible letter-key finger through the package's `SwipeGate` with every coalesced sample, lets go of its key once the gate makes it a swipe, draws its trail, and hands its path on when it lifts or another finger lands; holds a finger the gate leaves undecided at its lift until the next finger lands, typing its key first, or the gate's window passes, handing it on as a word; the gate never runs while swipe typing is off.
- `KeyVox Keyboard/Views/Components/KeyboardSwipeTrailView.swift`
  - Draws a swipe's trail in the theme's `KeyboardThemeSwipeTrail` style: a round-headed stroke with a head dot over nested glow layers, each a ribbon through a centripetal Catmull-Rom curve of the finger's samples tapering and fading with the distance back along the path, cut by distance into overlapping reused shape layers refreshed each screen frame while it shows; once the finger lifts the tail retracts into the head, keeping its taper, while the head dot blooms.
- `KeyVox Keyboard/Views/Components/KeyboardKeyFlipTransition.swift`
  - Plays the key flip between two sets of keys on the timing and turn its caller gives from `KeyboardKeyFlipWave`: leaving keys turn over edge-on, arriving keys turn in from edge-on, a key in both sets turns over in place, and with Reduce Motion the sets crossfade; animates only the keys' layers, so the arriving keys take touches from the start, and ends at once when asked.
  - A key laid out elsewhere or at another size than before the flip travels there as it turns and takes its new size while edge-on, or, with Reduce Motion, fades out and in through an empty keyboard; a flip started while one plays carries on from how the keys show.
- `KeyVox Keyboard/Views/Components/KeyboardKeyGridPage.swift`
  - One built-and-kept page of key rows per symbol page, keys mode, emoji-search row, emoji key, globe, field keys, and, for the letter page, letter layout combination, and whether it is shown where the keyboard may split, with its row-geometry helpers, so switching pages never rebuilds a page already shown.
  - A page that may split lays its rows out by `KeyboardSplitRowPlan`, joined or split, holds the hidden second copy of each key shown in both halves, and while split puts the number pad at the grid's right edge, or its left with the left-handed number pad on.
- `KeyVox Keyboard/Views/Components/KeyboardKeyTouchSession.swift`
  - One finger's key, typed location, current location, timestamp, rollover state, whether its key looks pressed, and, while it may become or is a swipe, its path, its trail, and, once it lifts undecided, where its word would have gone.
- `KeyVox Keyboard/Views/Components/KeyboardKeyView.swift`
  - Renders one key with two alternating labels so case switches only show and hide labels, the space bar's code of the language the keyboard types in (`KeyboardLanguageCodeLabel`) at its bottom right in the key's label color while the keyboard has more than one language, read by VoiceOver as the space bar's value by the language's full name, a number pad digit's letters under it on keys tall enough as shown on screen, judging a key under Display Zoom by its size before the zoom shrinks it, and the blue action look; draws no per-key blur and gives its shadow an explicit rounded path.
- `KeyVox Keyboard/Views/Components/KeyboardLanguageCodeLabel.swift`
  - The short code of the language the keyboard types in, shown faintly in a compressed font for as long as the keyboard has more than one language, as on Apple's keyboard.
- `KeyVox Keyboard/Views/Components/KeyboardHeldKeyPopupView.swift`
  - Renders a held key's popup cells from the package's `HeldKeyPopupLayout`, highlighting the cell under the finger.
- `KeyVox Keyboard/Views/Components/KeyboardSuggestionBarView.swift`
  - Leading, primary, and trailing suggestion slots, each a `KeyboardSuggestionWordButton`, the autocorrection in a heavier weight, up to three emoji splitting the trailing slot, each emoji drawn through `KeyboardEmojiGlyphView`, a soft glow in the keys' label color baked into the picture of an emoji that would blend into its key, taps that select an item, and long presses that report it instead; a rescued dictation as one suggestion across the whole bar, truncated at the end, in place of the slots; and blank suggestions, as on the keys, while the space bar is a trackpad.
- `KeyVox Keyboard/Views/Components/KeyboardSuggestionWordButton.swift`
  - One word slot of the suggestion bar: leaves a word that fits where the button's own layout centers it, and moves a word too long for the slot where `KeyboardSuggestionTitlePlacement` puts it, showing its end, with a gradient mask on its title fading its beginning out toward the slot's leading edge and hiding what lies past it, with no ellipsis.
- `KeyVox Keyboard/Views/FullAccessView.swift`
  - Full-screen keyboard-only instructional view shown when the user needs to enable Full Access.

### Keyboard Typing and Predictions

- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/PredictiveTypingSession.swift`
  - UI-independent typing state of one text field: the host reports taps, and text changes with the text on both sides of the cursor, and asks for the `TextEdit` that space, return, word-ending characters, picked-word spacing, a swiped word, or a suggestion tap should apply. Owns autocorrection undo, previous-word revision requests, deleted-into correction holds, picked-word runs, the record of a word just swiped in, which goes in with no space after it, or with one when a word follows the cursor, and the next swiped word goes in after a space only when the record's word has none after it (swiping "big" then "red" into "a |dog" gives "a big red dog"), ends uncorrected at space, and ends early through `forgetSwipedWord()`, as when the cursor or the field moves; delete pressed right after the swipe deletes the record's word whole, keeping the space put before it (`swipedWordDeleteEdit`), until the user does anything else (`endSwipedWordDeletion()`); and the suggestion bar's emoji word. Use from one thread only.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/PredictionComputer.swift`
  - Computes the suggestion bar and space-bar autocorrection for a `PredictionRequest`, with sentence openers after the previous sentence or, right after a sentence opening mark (`sentenceOpeningMark`), after that mark, revisions for a `RevisionRequest`, and the intended letter for a contested tap, the accent key's among them; takes the keyboard geometry, personal vocabulary, and learned vocabulary from the host.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/TypingLanguage.swift`, `TypingLanguageManifest.swift`, and `TypingLanguageResources.swift`
  - One bundled typing language read from its `PredictiveData/<language>` folder: its files (a regional variant's data files from the folder its `language.json` names in `sharedDataFolder` where it has none of its own), and from its `language.json` its default letter layout and the alternatives Apple's keyboard offers in Apple's order, edit letters, vowels, always-capitalized words (`WordCasing`), quotation marks (`SmartQuotes`) with the space the quote key types inside double marks, such as French's no-break space, its accent key (`AccentKey`), and text rules (`TypingTextRules`: the apostrophe it types inside words, whether a period after a digit ends a sentence, and the marks that open a sentence before its first word, which `startsSentence(after:)` reads); `offersSwipeTyping` tells whether it bundles a swipe model. The bundled languages are English (`en`), German (`de`), Spanish (`es`), Latin American Spanish (`es-419`), French (`fr`), and French (Canada) (`fr-CA`).
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxTypingLanguageCatalog/`
  - The `KeyVoxTypingLanguageCatalog` product: `TypingLanguageCatalog` lists every folder in a copy of `PredictiveData` that has a `language.json`, reading only that file, and finds the copy inside another bundle by the typing package's resource bundle name; `TypingLanguageLetterLayouts` decodes a language's identifier, default layout, and alternatives from it, the single reader of those fields, which `TypingLanguage` uses too. `TypingLanguageCatalog+Bundled.swift` in the main target reads the package's own copy. `LetterKeyLayoutFile` reads one letter layout's file, its name, its rows (`LetterKeyRow`), and how its shift and delete keys are drawn, from a copy of the data inside another bundle, opening only that file, so the containing app can draw the top row of the user's letter layout; `LetterKeyLayout` decodes the same file through it, and the main target re-exports this product (`KeyVoxTypingLanguageCatalog+Exported.swift`), so hosts that import `KeyVoxPredictiveKeyboard` use `LetterKeyRow` as part of it.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/LetterKeyLayout.swift` and `Sources/KeyVoxTypingLanguageCatalog/LetterKeyRow.swift`
  - One of Apple's letter layouts read from `PredictiveData/letter_layouts/<layout>.json`, one file per Apple layout name (QWERTY, QWERTZ, QWERTZ-German, AZERTY, AZERTY-French, QWERTY-Spanish, QWERTY-Accents, QWERTZ-Accents, Dvorak) holding the letter rows of Apple's iOS 27.2 iPhone keyboard: each row's character keys, shift and delete keys, and padding, with their widths in letter keys, every row equally wide, and whether shift and delete fill the padding beside them (`shiftAndDeleteFillPadding`, only QWERTY). The engine aims touches at its letters before the keyboard reports its key frames (`defaultGeometry`), and the keyboard draws its rows from the same layout.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/KeyVoxPredictiveKeyboardResources.swift`
  - Lets a host outside an app bundle, such as the Android engine, point the typing package at its unchanged SwiftPM resource bundle before the first typing language loads.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/PredictiveEngine.swift`
  - Loads a typing language's dictionary, context model, rankers, accent overlay, and word lists, and bridges to the `KeyVoxPredictiveNative` LatinIME target, handing it the language's edit letters and vowels, and the letter keys' frames with the space bars' frames: every search runs on the letter keys alone, and, when the typed letters are no dictionary word and a typed letter's touch lies near a space bar, a second search in a session of its own runs on the letter keys and the space bars only to add the two-word readings that put a missed space where a letter was tapped beside a space bar.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/TypingLanguageDictionary.swift` and `Sources/KeyVoxPredictiveNative/KeyVoxPredictiveDictionary.cpp`
  - A typing language's bundled dictionary opened on its own, without the context model, rankers, or keys an engine loads, answering only whether it has a word, as the engine's `wordIsValid` does; its file is let go with it.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/EverydayKnownNames.swift` and `MissingApostrophe.swift`
  - Which of the user's known names are everyday words of any of the user's typing languages, or such words written without their apostrophe, checked against each language's dictionary opened alone (a language's capital-only spellings excepted) and let go; `PredictionComputer.updateVocabulary` treats them as its own language's everyday words. `MissingApostrophe` is the shared check of a word written without its apostrophe.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/NoisyChannelCorrector.swift`, `SuggestionCandidateRanker.swift`, `MissingSpaceCorrector.swift`, `TouchAlignmentScorer.swift`, and `ContextLanguageScorer.swift`
  - Score candidates by context likelihood against where the touches landed, a letter with a key of its own on the layout aimed at that key, an accented letter without one at its plain letter's key, and a letter only a held key's popup offers at that key (`KeyCenterMap`), decide when space replaces the typed word, rank completions and corrections on one score, and read a typed word as two words whose space was missed, the space tapped as a letter beside the space bar among them.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/SuggestionBar.swift` and `SuggestionBarComposer.swift`
  - Role-based suggestion-bar model (primary, leading, trailing, and emoji items) and its composition while a word is typed, between words, and for putting a correction back.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/PersonalVocabulary.swift` and `PersonalWordForms.swift`
  - The user's KeyVox Dictionary entries, known names, and text replacements, and how their words take the entry's capitals.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/TypingMemory.swift`, `TypingMemoryFile.swift`, `CorrectionRejections.swift`, `LearnedWords.swift`, `LearnedCapitals.swift`, and `LearnedVocabulary.swift`
  - What the keyboard learns from typing: turned-down corrections, learned words, and learned capitals, shared by every session while the keyboard runs, saved to a host-chosen JSON file under a reset generation, and forgettable per word.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/HeldKeyCharacters.swift` and `HeldKeyPopupLayout.swift`
  - Bundled held-key characters per key with the side each popup opens toward, and the popup cell layout that reaches the keyboard's edge and spills to the other side, or takes a second row, when an offer does not fit; a centered offer, such as the web endings, keeps its listed order and slides along to stay on the keyboard.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/SmartQuotes.swift`, `CharacterList.swift`, `TypingTextContext.swift`, and `TypingTextRules.swift`
  - The typing language's opening and closing quote marks, its bundled character lists that end words, shape picked-word spacing, or suppress next-word suggestions, and the word and sentence context read around the cursor by the language's text rules (German's apostrophe "‘" inside words, its ordinal numbers' periods, which end no sentence).
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/WebEndings.swift`
  - The web endings a web address field's key types and offers, chosen as Apple's keyboard chooses them from the device's region and languages and the keyboard's languages, from the lists of Apple's keyboard files (`PredictiveData/web_endings.json`, written by `Tools/AppleKeyboardBaseline/write_web_endings.py`).
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/AccentKey.swift` and `PredictionComputer+AccentKey.swift`
  - The typing language's accent key, from its `language.json`: what the key shows and types after the text (a mark that makes a known word, the apostrophe for an elided word, the letter's usual mark, the apostrophe, or its own character), the edit putting a mark on the letter before the cursor, and the computer's answer with the dictionary's words.
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/Swipe/`
  - Swipe typing, one job per file: `SwipeGate` (tap versus swipe), `SwipeTouchSample`, `SwipeKeyboardFrame` (live key geometry into the model's frame), `SwipePathResampler`, `SwipeMotionFeatures`, `SwipeTensorFile` (memory-mapped fp16 weights), `SwipeMath` (Accelerate kernels with plain-Swift fallbacks), `SwipeEncoderNetwork`, `SwipeDecoderNetwork`, `SwipeLexiconFormat`, `SwipeLexiconBuilder`, and `SwipeLexicon` (the memory-mapped key-path trie), `SwipeVocabulary` (the words the trie holds beside the dictionary's), `SwipeLetterForm` (a word's letters as the model reads them: its own keys' letters keep their accents, `spelledLetters` are spelled out), `SwipeKeys` (the model's letters on the layout shown, a letter without a key of its own on its base letter's), `SwipeBeamSearch`, `SwipeKeyVisits` (a swipe lined up with a key path), `SwipeKeyLoop` (loops around keys, which double their letters), `SwipeKeySquiggle` (squiggles over keys, which double them as loops do), `SwipeTwinFacts` (what the language's data says about a doubled-letter twin), `SwipeLandingKey` (where a swipe lands, between words that differ only in their first key), `SwipeLiftKey` (where a swipe lifts: a word ending far from it never outranks one ending on a key it lifted on), `SwipeCandidateScoring`, `SwipeModelSettings` (`swipe.json`), `SwipeWordDecoder`, `SwipeDecoding` (the computer's loaded decoder and the user's-words lexicon), `SwipeCandidate`, `SwipeWordCase`, `TypingLanguage+Swipe` (`offersSwipeTyping`: whether the language bundles a swipe model), and `PredictionComputer+Swipe` (`swipeWords(for:previousWords:wordCase:limit:)`, written as typing writes words).
- `Packages/KeyVoxPredictiveKeyboard/Sources/KeyVoxPredictiveKeyboard/TypedWordTouches.swift`
  - Where each letter of the word before the cursor was tapped, kept only while the taps line up with its letters; tells a word the user tapped out apart from one the cursor was moved into.
- `KeyVox Keyboard/Core/Prediction/KeyboardPredictionCoordinator.swift`
  - Runs the shared typing session on the main thread and suggestion work on a serial background engine, publishing a result only when no newer request was made; at a word boundary it uses the current result or computes it on the spot so a fast space never skips an autocorrection. Contested-tap checks run on a second engine so keys such as delete never wait for suggestions. Swipes decode on the suggestion engine's queue; anything typed before a swipe's word arrives waits for it, a word whose place moved meanwhile goes nowhere, and once the word goes in the bar shows suggestions for it with no autocorrection, which space never applies to a word just swiped in. The separator ending a word just swiped in goes in as the keyboard's own edit, never the space key's double-space period, and that word's record ends once the cursor or the field moves from where the word left it. Delete pressed right after a swipe asks the session for the edit deleting the swiped word whole.
  - Never rereads the document proxy when background work finishes: a swipe's word is checked against the place recorded on the main thread after every change to the text or cursor, the host's and the keyboard's own, and typed from the text read when the swipe ended.
- `KeyVox Keyboard/Core/Prediction/KeyboardPredictionEngine.swift`
  - Serial-queue owner of one lazily created `PredictionComputer` for one typing language, holding geometry until the engine exists, keeping the vocabulary, with its known names that are everyday words of the selected languages, and the learned words handed over last for the next engine, the host handing over the new language's learned words when the language changes, and remembering when the engine cannot load; a change of language lets go of the engine and its letter key and space bar frames, so only that language's files stay loaded.
- `KeyVox Keyboard/Core/Prediction/KeyboardSwipePlace.swift`
  - Where a swiped word goes: the field, counted on the main thread and named by its document identifier, which is new each time a field takes focus, and the text around the cursor when its swipe ended, so a word whose cursor or field moved goes nowhere.
- `KeyVox Keyboard/Core/Prediction/KeyboardTypingLanguage.swift`
  - The typing language the keyboard types in, shared by its engines, typing session, letter rows, held keys, word-ending characters, and quote keys: one of the user's selected languages (`KeyboardTypingLanguageSelection`, read through `KeyboardAppSettingsStore`) in the layout chosen for it, the one last typed in or the first selected when that one was removed, reread by `adoptSettings(_:)`; holds the bundled `TypingLanguageCatalog` and loads only the active language.
- `KeyVox Keyboard/Core/Prediction/KeyboardTypingTraits.swift`
  - Resolves what the letter keyboard may do in the focused field from its keyboard type, content type, secure entry, autocorrection, and autocapitalization traits, narrowed by the shared keyboard typing settings; a feature the field turns off stays off. Swiping also stays off in a typing language without a swipe model (`TypingLanguage.offersSwipeTyping`). Carries the field's `KeyboardFieldKeys`.
- `KeyVox Keyboard/Core/Prediction/KeyboardEverydayKnownNames.swift`
  - Works out `EverydayKnownNames` for the user's known names and selected typing languages on the suggestion engine's queue, again only when the names or the selected languages change, so each new field and each change of language reuses the last answer.
- `KeyVox Keyboard/Core/Prediction/KeyboardPersonalVocabularyBuilder.swift`
  - Builds `PersonalVocabulary` from KeyVox Dictionary phrases and the system supplementary lexicon, treating lexicon entries whose input matches their text, ignoring case, as known names and the rest as text replacements.
- `KeyVox Keyboard/Core/Prediction/KeyboardTypingMemory.swift`
  - One typing language's memory, loaded from and saved to its `KeyboardTypingMemoryLocation` file off the main thread after a short delay, never saved over a newer reset of every language or of its own, and cleared when the containing app's reset is adopted; `current` is the memory of the language the keyboard types in, shared by every keyboard view while the extension runs and loaded again when the language changes, unless the one let go still has a save to make or write, which is taken back instead.

### Keyboard Emoji

- `Packages/KeyVoxEmoji/Sources/KeyVoxEmoji/EmojiCatalog.swift` and `EmojiCatalog+KeyboardSections.swift`
  - Bundled emoji catalog in the system emoji keyboard's categories and order, with names and skin-tone versions, filtered into keyboard sections by the host's drawability check.
- `Packages/KeyVoxEmoji/Sources/KeyVoxEmoji/EmojiSearch.swift` and `EmojiPredictions.swift`
  - Word-prefix emoji search with whole-word matches first, and the suggestion-bar emoji for a word, which the search returns first so the two agree, each read from the typing language's folder of `EmojiData`, or, for a regional variant without one, its language's (`EmojiDataLocator.swift`).
- `Packages/KeyVoxEmoji/Sources/KeyVoxEmoji/EmojiFrequentlyUsed.swift`
  - Codable Frequently Used ranking with decaying scores, bundled starters that fill what used emoji leave, ordering of other emoji lists by use, and whether any emoji was used.
- `Packages/KeyVoxEmoji/Sources/KeyVoxEmoji/EmojiTwoPersonTones.swift`
  - Maps two-person emoji versions to and from each person's tone.
- `KeyVox Keyboard/Core/Emoji/KeyboardEmojiSections.swift`, `KeyboardEmojiSearchIndex.swift`, and `KeyboardEmojiPredictionsIndex.swift`
  - Shared indexes that read the bundled catalog once, and the search and suggestion-bar emoji of the language the keyboard types in, off the main thread, keeping one language's at a time: the bar's reads the new language's after a switch where the field offers suggestions, otherwise when the search next opens, and the search's when it next opens, finding nothing until then and ignoring requests a later one replaced.
- `KeyVox Keyboard/Core/Emoji/KeyboardEmojiSupport.swift`
  - Asks the system emoji font whether it draws an emoji as one picture so the keyboard offers only emoji this phone shows.
- `KeyVox Keyboard/Core/Emoji/KeyboardEmojiFrequentlyUsedStore.swift` and `KeyboardEmojiSkinToneStore.swift`
  - App Group persistence for the Frequently Used ranking and the skin tone last chosen per emoji.
- `KeyVox Keyboard/Core/Emoji/KeyboardEmojiPanel.swift` and `KeyboardEmojiCategoryMemory.swift`
  - Closed, browsing, and searching panel state, and where a category tap scrolls the grid.
- `KeyVox Keyboard/Core/Emoji/KeyboardEmojiGridGeometry.swift`, `KeyboardEmojiSearchGeometry.swift`, `KeyboardEmojiSkinTonePickerLayout.swift`, `KeyboardEmojiSearchSkinTonePickerLayout.swift`, and `KeyboardEmojiTwoPersonPickerLayout.swift`
  - Measured layout math for the emoji grid, the search field and results (including the extra keyboard height while searching), and the skin-tone and two-person pickers, which stay inside the space they show in, every measured size shrunk by the Display Zoom size scale they are given.
- `KeyVox Keyboard/Core/Emoji/KeyboardEmojiGlyphRenderer.swift`
  - The one shared emoji renderer, adapted from Hex: draws emoji with a private copy of the emoji font, replaced every 32 emoji and once drawing pauses, keeps finished pictures in a 2 MB least-recently-used cache, each placed where a centered label drew it, and draws emoji that are measured rather than shown straight into the caller's bitmap exactly where text drew them; emptied on a memory warning.
- `KeyVox Keyboard/Views/Emoji/KeyboardEmojiGlyphView.swift`
  - Shows one emoji from the shared renderer centered where a centered label drew it, with an optional glow drawn into its picture with the same shadow text draws, and falls back to text only when the renderer cannot draw it.
- `KeyVox Keyboard/Core/Emoji/KeyboardEmojiContrastCheck.swift`
  - Draws an emoji once with the shared emoji renderer and reports whether most of it is too close in color, lightness and hue together, to the key it sits on to stand apart, which only a dark key can cause, against the key's fill laid over the appearance's background, remembering each answer per emoji and key color.
- `KeyVox Keyboard/Core/Emoji/KeyboardEmojiSilhouetteRenderer.swift`
  - Draws a two-person emoji, from the shared emoji renderer, with each unchosen person as a solid gray silhouette, attributing outline and clothing pixels to the nearest person and keeping a joining heart in color.
- `KeyVox Keyboard/Core/Clips/KeyboardStarredClipsStore.swift`
  - The starred clips and Scratch's text the Clips drawer shows, read through `KeyVoxIPCBridge` from the file the containing app hands over each time they are asked for, so the keyboard never opens the page store and holds none of it while the drawer is closed. An order the drawer gives the starred clips is left for the app to save and counts here at once.
- `KeyVox Keyboard/Core/Clips/KeyboardClipsDrawerLayout.swift`
  - Where the Clips drawer puts its tiles: one column as wide as the drawer, each tile as tall as a key and as far apart as keys are, the height of the list, how far the list fades at an edge more of it continues past and how long that fade takes to come and go, how much a lifted tile grows, no more than the room at the drawer's sides lets it show whole, and where a held tile grows to when it shows more of its text: two rows, down, up, or about its middle, inside the part of the list that shows whole.
- `KeyVox Keyboard/Views/Clips/KeyboardClipsDrawerView.swift`, `KeyboardClipsDrawerView+Reorder.swift`, and `KeyboardClipsDrawerView+Grow.swift`
  - The Clips drawer: the starred clips in the user's order, then Scratch, always last, in a list that scrolls and fades at an edge more of it continues past, the fade easing in and out as the list leaves or reaches the edge, with a line under Scratch when no clip is starred; a tap on a tile shows the tile's held-down look for a moment and then reports its text, and a long press and a drag lifts a starred clip and moves it among the starred ones, the others making room (`ClipReorderLanding`), reporting the new order when it lands; a clip dragged past the drawer's top or bottom scrolls the list. Scratch never moves. The same long press grows a tile whose text is cut off on its one line to two rows, over its neighbors, until it is let go or, for a clip, starts to be dragged.
- `KeyVox Keyboard/Views/Clips/KeyboardClipsDrawerAutoscroll.swift`
  - The frame clock that scrolls the Clips drawer while a lifted clip is held past its top or bottom, and how fast: faster the further past the edge, up to a whole tile past it.
- `KeyVox Keyboard/Views/Clips/KeyboardClipsDrawerTileView.swift`
  - One tile, drawn as a key: a starred clip on the letter keys' fill washed in its color, a bar of the color along its leading edge, its shape in the color, and one line of its text in the user's page typeface; or Scratch on the special keys' fill with its mark, its name, and one line of its text. Follows the keyboard theme and appearance, shrinks with Display Zoom, shows the keys' pressed fill while held down or just tapped, and while lifted grows, casts a shadow, and is drawn on a stand-in for the keyboard's backdrop so nothing shows through it. Says whether its text is cut off on its one line, and can grow taller to show the text on as many lines as fit under its first row, its border and shadow easing with its size.
- `KeyVox Keyboard/Views/Clips/KeyboardDrawerWaveReveal.swift`
  - Shows or hides a view beneath the keys in step with the wave that turns them: a soft-edged mask that crosses the view the way the wave goes, or a fade with Reduce Motion.
- `KeyVox Keyboard/Views/Clips/KeyboardClipsCopy.swift`
  - The Clips drawer's wording: Scratch's name and the line shown when no clip is starred.
- `KeyVox Keyboard/Views/Emoji/KeyboardEmojiPageView.swift` and `KeyboardEmojiPageView+SkinTones.swift`
  - Sideways-scrolling emoji grid over the category bar, showing and typing each emoji in its chosen tone, with held-emoji skin-tone and two-person pickers; shrinks the grid, the gap above the bar, the bar, and the pickers by the size scale `KeyboardRootView` gives it under Display Zoom.
- `KeyVox Keyboard/Views/Emoji/KeyboardEmojiCategoryBar.swift` and `KeyboardEmojiCategoryBar+Scrub.swift`
  - The bar with the key back to the typing keys, a button per category, and delete, plus finger scrubbing along the categories, its keys, pictures, label, and circle shrunk by the size scale the emoji page gives it under Display Zoom.
- `KeyVox Keyboard/Views/Emoji/KeyboardEmojiSearchFieldView.swift`, `KeyboardEmojiSearchResultsView.swift`, and `KeyboardEmojiSearchResultsView+SkinTones.swift`
  - The search field in the toolbar's place, the single scrolling row of results, and the picker a held result opens, their sizes shrunk by the size scale `KeyboardRootView` gives them under Display Zoom.
- `KeyVox Keyboard/Views/Emoji/KeyboardEmojiSkinTonePickerView.swift`, `KeyboardEmojiTwoPersonPickerView.swift`, `KeyboardEmojiChoiceHighlightView.swift`, and `KeyboardEmojiPickerPanelShape.swift`
  - Picker rendering, each choice and the two-person picker's plain emoji drawn through `KeyboardEmojiGlyphView`, with one shared choice highlight for both pickers in light and dark appearance and one panel-and-stem outline, the corners, shadow, and highlight shrunk by the size scale their owner gives them under Display Zoom.
- `KeyVox Keyboard/Views/Emoji/KeyboardEmojiCell.swift`, `KeyboardEmojiGridLayout.swift`, and `KeyboardEmojiCategoryStyle.swift`
  - Grid cells that show their emoji through `KeyboardEmojiGlyphView`, labeled by their emoji for VoiceOver, the collection layout that places each emoji from `KeyboardEmojiGridGeometry`, and each category's bar symbol and VoiceOver wording.

### Keyboard Themes

- `Packages/KeyVoxKeyboardThemes/Sources/KeyVoxKeyboardThemes/KeyboardThemeID.swift`
  - The themes a user can choose, each saved by its raw value, and the resolution that falls back to the KeyVox theme when no valid theme is saved.
- `Packages/KeyVoxKeyboardThemes/Sources/KeyVoxKeyboardThemes/KeyboardThemeCatalog.swift` and `KeyboardThemePlatform.swift`
  - Looks up each theme's palette per platform; iOS is the only platform defined today.
- `Packages/KeyVoxKeyboardThemes/Sources/KeyVoxKeyboardThemes/KeyboardThemePalette.swift`, `KeyboardThemePalette+iOSKeyVox.swift`, and `KeyboardThemePalette+iOSClassic.swift`
  - The colors a theme gives the keys: letter, special, and toolbar key fills with their pressed and disabled looks and key opacity, the key outline, a toolbar key that is on and its foreground, key popups with their outline, characters, and held-key highlight, the cancel key's border, the microphone button's background and microphone, and the swipe trail (`KeyboardThemeSwipeTrail.swift`: its stroke, head-dot, and glow colors and widths per appearance, nested glow layers, tail length, taper, opacity falloff, and band overlap, head-dot size, lift retraction and its timing curve, and bloom); the KeyVox and Classic iOS palettes.
- `Packages/KeyVoxKeyboardThemes/Sources/KeyVoxKeyboardThemes/KeyboardThemeColor.swift`, `KeyboardThemeShade.swift`, `KeyboardThemeRGBA.swift`, `KeyboardThemeSystemColor.swift`, `KeyboardThemeKeyOpacity.swift`, `KeyboardThemeColor+iOSKeyBorder.swift`, and `KeyboardThemeColor+iOSMicrophone.swift`
  - Platform-neutral color values: light and dark shades given as explicit sRGB values or platform system colors, per-appearance key fill opacity, the shared iOS key outline, and the shared iOS microphone color the Classic light swipe trail also draws in.
- `KeyVox Keyboard/Core/Theme/KeyboardThemeTrait.swift`
  - Custom UIKit trait that carries the chosen theme down the keyboard's views and resolves its iOS palette from a trait collection.
- `KeyVox Keyboard/Core/Theme/KeyboardThemeColor+UIKit.swift`
  - Builds dynamic `UIColor`s that resolve a palette color from the theme and light or dark appearance in the traits they resolve with, mapping package system colors to UIKit system colors.
- `KeyVox Keyboard/Core/KeyboardStyle.swift`
  - Takes the themed key, popup, active-key, cancel-border, microphone-background, and microphone colors and the themed key tint opacity from the palette.
  - Also compiled by the containing app, with the two `Core/Theme/` files, so its pictures of the keyboard toolbar use the keyboard's own colors and key measurements.

### Tests

- `KeyVoxiOSTests/App/`
  - Onboarding state, Dictation Shortcut intro scheduling, onboarding keyboard-tour state, keyboard access probing, app haptics decisions, settings persistence, KeyVox Vibes latest-artifact persistence, Vibes intro/access/purchase semantics, shared paths, iCloud sync, weekly stats, Live Activity coordination, shortcut dictation coordination, URL routing, model manager behavior across rooted Whisper migration and Parakeet installs, keyboard typing-language selection, including the language the keyboard opens in, and keyboard letter layout names.
- `KeyVoxiOSTests/App/TTSPurchaseControllerTests.swift`
  - Deterministic copied-text playback monetization coverage for cached unlock state, two-free-speaks-per-day accounting, local day resets, and purchase or restore state transitions through the placeholder store abstraction.
- `KeyVoxiOSTests/Core/Audio/`
  - Audio input preference resolution and stop-time capture processing.
- `KeyVoxiOSTests/Core/Keyboard/`
  - Keyboard dictation control, latest-insertion change behavior, deterministic paragraph/list/Caps formatting, controller presentation lifecycle coverage, toolbar warning precedence, interaction haptics, text insertion behavior, letter-case shift state, the letter rows each of the typing language's letter layouts draws, held-delete word deletion, typing-memory reset and per-language typing memory, an existing English memory file loading unchanged, emoji category memory and styles, emoji grid, search, and picker geometry, emoji drawability, and cursor-trackpad helpers, the space-bar swipe that switches typing languages, swiped-word spacing and the whole-word delete right after a swipe over a shared test keyboard (`KeyboardSwipeTestKeyboard`), the key flip's wave timing, and where a suggestion word too long for its slot sits and fades.
  - The test target compiles every keyboard source except the keyboard's `Info.plist`, its `InfoPlist.xcstrings`, and privacy manifest.
- `KeyVoxiOSTests/Core/TTS/`
  - Deterministic copied-text playback coverage for PocketTTS engine runtime lifecycle, TTS manager lifecycle handoff rules and the Speak AU prewarm, the Speak AU fallback runtime's fallback and resume, system playback integration, buffering policy behavior, and the compute runway over simulated synthesis timelines.
- `KeyVoxiOSTests/App/Integration/SpeakAUFrameCodingTests.swift`
  - Frames and their chunk compute surviving the Speak AU message channel.
- `KeyVoxiOSTests/Views/`
  - Pure presentation-rule coverage for inline warning visibility, KeyVox Speak scene selection, and Home copied-text playback preparation spinner/progress behavior.
- `KeyVoxiOSTests/Core/Transcription/`
  - Transcription/session lifecycle, typed command outcomes, immediate microphone-release retry and timeout fallback, and interrupted-capture recovery behavior.
- `Packages/KeyVoxStyleRewrite/Tests/KeyVoxStyleRewriteTests/`
  - Package-level coverage for style request construction, token-aware chunk planning, chunk fallback/stitching, latest-utterance artifact serialization, Chill heuristics, and output repair.
- `Packages/KeyVoxLocalInference/Tests/KeyVoxLocalInferenceTests/`
  - Package-level coverage for local prompt formatting, adapter-aware generation behavior, and opt-in live model prompt suites for Polished, Casual, and the Polished gauntlet.
- `Packages/KeyVoxPredictiveKeyboard/Tests/KeyVoxPredictiveKeyboardTests/`
  - Package-level coverage for autocorrection, missing-space correction, word revision, deleted-into and remembered corrections, contact names and dictionary phrases, learned words, capitals, and suggestions, sentence endings and openers, picked-word spacing and repeated picks, swiped-word spacing and the whole-word delete right after a swipe, emoji suggestions, smart quotes, held-key characters and popup layout, character lists, the bundled letter layouts and the layouts each language names, the typing-language catalog, loading a language in each layout it offers and swipes decoded on that layout's keys, French's language, quotation marks, held-key popups as Apple's French keyboard draws them, picked-word spacing, and accent key, the typing-memory file, and the typing regression check (`TypingRegressionTests`), which types every bundled typing language's cases in `Fixtures/typing_regression` and matches their recorded text and suggestion bars exactly.
- `Packages/KeyVoxEmoji/Tests/KeyVoxEmojiTests/`
  - Package-level coverage for the catalog, keyboard sections, Frequently Used ranking, search, suggestion-bar emoji, and two-person tones.
- `Packages/KeyVoxKeyboardThemes/Tests/KeyVoxKeyboardThemesTests/`
  - Package-level coverage for saved-theme resolution and fallback, a distinct palette for every theme on every platform, key opacity bounds, every swipe trail being drawable, and the Classic light swipe trail matching the microphone's color.

## Change Tracking

- Update this file when iOS file ownership, target boundaries, or top-level runtime flow changes.
- Use [`ENGINEERING.md`](ENGINEERING.md) for lifecycle rules, onboarding contracts, IPC details, session behavior, and operational/testing policy.
- These two docs are the maintained iOS source of truth in this repo today.
