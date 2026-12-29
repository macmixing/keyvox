# KeyVox iOS Code Map
**Last Updated: 2026-12-12**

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
- **`../Packages/KeyVoxCore/`**: shared dictation pipeline, provider seams, dictation-language values/display names, the Whisper Base language catalog and service configuration, provider-specific VAD coordination, deterministic paragraph/list state and variant handling, dictionary store, post-processing order, model-artifact cleanup, audio-file loading, packaged file-type resources, guarded compact-time/date/math normalization, silence heuristics, and list formatting behavior.
- **`../Packages/KeyVoxLinguistics/`**: `KeyVoxPronunciation` for the English lexicon and phonetic encoding, linguistic provider contracts, native and portable analyzers, UTF-16 token/range models, feature availability, language normalization, analysis-health evaluation, and lazy health-based fallback routing.
- **`../Packages/KeyVoxModels/`**: shared Whisper Base artifact identity and streaming model-file checksum verification used by the app-owned installer.
- **`../Packages/KeyVoxState/`**: shared observable-state boundary that preserves Combine behavior on Apple platforms.
- **`../Packages/KeyVoxPromotions/`**: campaign manifest loading, eligibility, selection, persistence, and published campaign state.
- **`../Packages/KeyVoxClips/`** owns the clip model, filter matching and availability, starred order, grid rules (`ClipGridSlots`, `ClipGridColumns`), drag ordering (`ClipReorderArrangement`), automatic look assignment, the starred-clips snapshot including Scratch's text and place, and their package tests.
- **`../Packages/KeyVoxSync/`**: the KeyVox database, its storage, and iCloud sync: the one shared data layout (versioned `KeyVoxData` model with the `Scratch` and `Clip` entities and their record classes, each record stamped with the layout version it was written with), the main container the app always uses, persistent history merging with a saved token, the 30-day history purge, and the separate iCloud container that runs while the network is reachable, with package tests.
- **`../Packages/KeyVoxVoiceActivity/`**: shared Silero model, VAD protocol/configuration, actor-isolated detector, live detector for the live meter, and speech-runtime bridge.
- **`../Packages/KeyVoxPredictiveKeyboard/`**: UI-independent typing prediction and correction for each bundled typing language, built on a bundled AOSP LatinIME native target with KeyVox ranking: the shared `PredictiveTypingSession`, `PredictionComputer`, noisy-channel and missing-space correction, completions, next-word and sentence-opener suggestions, swipe typing (the bundled swipe model's inference, the lexicon-constrained word search over the bundled dictionary and the user's own words, and the tap-versus-swipe gate), personal vocabulary, typing memory and its file, held-key characters and popup layout, smart quotes, bundled language data, and package tests; its `KeyVoxTypingLanguageCatalog` product lists the bundled typing languages and the letter layouts each offers without loading them, for hosts that do not type, such as the containing app; its `KeyVoxTypingSimulation` product types planned taps through the typing session on the KeyVox letter page's key frames, for `Tools/KeyVoxTypingHarness` and the package's typing regression check (`Tests/KeyVoxPredictiveKeyboardTests/Fixtures/typing_regression`).
- **`../Packages/KeyVoxEmoji/`**: UI-independent emoji catalog in the system emoji keyboard's categories and order, emoji search, Frequently Used ranking, suggestion-bar emoji by word, two-person skin tones, bundled emoji data, and package tests.
- **`../Packages/KeyVoxKeyboardThemes/`**: UI-independent keyboard theme identifiers with their saved-value fallback, the per-platform theme catalog, each theme's light and dark key palette and swipe trail style, and package tests.
- **`../Packages/KeyVoxTextComposition/`**: platform-neutral leading-capitalization, leading-spacing, quotation-mark context, sentence-boundary, adjacent terminal-punctuation, and trailing-separator policy used immediately before insertion.
- **`../Packages/KeyVoxWhisper/`**: local `whisper.cpp` wrapper package consumed through the shared `WhisperService`, including request parameters and snapshots, compute policy, encoder configuration, segments, and iterable language identifiers.
- **`../Packages/KeyVoxParakeet/`**: local Parakeet runtime package with a public backend seam and the Core ML backend used by the iOS app.
- **`../Packages/KeyVoxTTS/`**: PocketTTS runtime actor, its warm-up, Core ML inference helpers, tokenizer support, text normalization, chunk planning, audio-frame streaming contract with each frame's chunk compute, and package tests for deterministic text preparation behavior.
- **`../Packages/KeyVoxLocalInference/`**: llama.cpp-backed local GGUF inference package with chat-template formatting, optional LoRA adapter attachment, a context that grows with the request, quiet llama logging, cancellation, greedy decoding, reply guesses from the source text on iPhone and iPad, token accounting, and opt-in live model tests.
- **`../Packages/KeyVoxVibesAdapters/`**: bundled KeyVox-trained LoRA adapter resources and typed adapter catalog used by the app's local Vibes model manager.
- **`../Packages/KeyVoxStyleRewrite/`**: reusable dictation style transform package, style request construction, token-aware chunk planning, model-response orchestration, output repair, Chill heuristic formatting, latest-utterance artifact models, and package tests for transform behavior.
- **`KeyVoxiOSTests/`**: deterministic tests for onboarding state, keyboard-tour routing, settings persistence, KeyVox Vibes artifact persistence, iCloud sync, weekly stats, model lifecycle, copied-text playback policy and lifecycle, the Speak AU fallback and frame coding, model download recovery, microphone permission handling, text input helpers, letter-case shift state, word deletion, typing-memory reset, emoji page and search geometry, cursor-trackpad behavior, and transcription/session orchestration.
- **`iOS/Docs/`**: iOS-local source of truth. `CODEMAP.md` tracks folder and area ownership; `ENGINEERING.md` tracks invariants, contracts, and operational policy.

## Contributor Notes

- Keep iOS-only platform behavior inside the iOS targets. Shared dictation processing and dictionary logic belong in `KeyVoxCore`; shared editor-adjacent composition policy belongs in `KeyVoxTextComposition`.
- Keep the keyboard extension thin. It should transport commands, render keyboard UI, insert final text, and perform artifact-scoped Vibes changes only for untouched KeyVox insertions by asking the containing app to rewrite; it must not become an alternate owner of dictation recording, app onboarding, local rewrite model loading, or broad arbitrary host-text transformation.
- Keep typing prediction, correction, and typing-memory rules in `KeyVoxPredictiveKeyboard`, and emoji data, search, and ranking rules in `KeyVoxEmoji`. The keyboard's `Core/Prediction/` and `Core/Emoji/` files adapt those packages to the document proxy, threads, App Group storage, and keyboard geometry rather than re-implementing their rules.
- Keep app-extension and app-widget contracts centralized in `KeyVoxIPCBridge`; do not duplicate App Group keys, timestamps, or Darwin notification names.
- Keep onboarding state separate from settings state. `OnboardingStore` is the routing owner for onboarding progress and launch flags.
- Keep the keyboard root layout stable. The warning toolbar is intentionally layered as an overlay instead of participating in the main keyboard stack layout.
- Update [`ENGINEERING.md`](ENGINEERING.md) whenever lifecycle rules, IPC contracts, onboarding routing, Live Activity behavior, or model recovery behavior change.

## Directory Index

Folders only; each area's owners are under Runtime Map. Files directly in `iOS/`: `CHANGELOG.md`, `KeyVox iOS.xctestplan`, `app-update-policy.json` (public minimum-supported-version manifest), `Launch Screen.storyboard`, and `LaunchLogo.png`.

```text
iOS/
├── Docs/                          engineering docs
├── KeyVox iOS.xcodeproj/
├── Shortcuts/                     editable sources of the bundled shortcuts
├── KeyVox iOS/                    containing app
│   ├── App/                       app state, policy, and integration (no views)
│   │   ├── AppReview/
│   │   ├── AppUpdate/
│   │   ├── Clips/
│   │   ├── Composition/
│   │   ├── Feedback/
│   │   ├── iCloud/
│   │   ├── Integration/
│   │   ├── KeyboardLanguages/
│   │   ├── KeyboardToolbar/
│   │   ├── KeyVoxSpeak/
│   │   ├── KeyVoxVibes/
│   │   ├── Lifecycle/
│   │   ├── LiveActivity/
│   │   ├── Onboarding/
│   │   ├── Page/
│   │   ├── PageStorage/
│   │   ├── Presentation/
│   │   ├── Promotions/
│   │   ├── Purchases/
│   │   ├── Routing/
│   │   ├── ScratchClips/
│   │   ├── Shortcuts/
│   │   └── Stats/
│   ├── Core/                      runtime services
│   │   ├── Audio/
│   │   ├── Downloads/
│   │   ├── Extensions/
│   │   ├── LocalRewriteModel/
│   │   ├── ModelDownloader/
│   │   ├── StyleRewrite/
│   │   ├── Transcription/
│   │   └── TTS/
│   │       ├── SpeakAU/
│   │       ├── TTSManager/
│   │       └── TTSPlaybackCoordinator/
│   ├── Resources/                 string catalogs, fonts, StoreKit config, setup videos, signed shortcuts, voice previews
│   │   ├── DictationShortcutSetup/
│   │   ├── KeyboardLanguages/
│   │   ├── KeyVoxSpeak/
│   │   ├── Onboarding/
│   │   ├── Shortcuts/
│   │   ├── SpeakAnywhereSetup/
│   │   └── TTSVoicePreviews/
│   └── Views/                     SwiftUI shell and feature views
│       ├── Clips/
│       ├── Components/
│       │   ├── App/
│       │   └── SpeakMark/
│       ├── DictationShortcutSetup/
│       ├── DictionaryTabView/
│       ├── HomeTabView/
│       │   └── TTS/
│       ├── KeyboardToolbar/
│       ├── KeyVoxSpeak/
│       ├── KeyVoxVibes/
│       ├── LanguageList/
│       ├── Onboarding/
│       │   └── Tour/
│       ├── Page/
│       ├── Scratch/
│       ├── ScratchClipsIntro/
│       ├── SettingsTabView/
│       ├── SpeakAnywhereSetup/
│       ├── SpeakReader/
│       └── SpeakVoices/
├── KeyVox Keyboard/               keyboard extension
│   ├── App/                       KeyboardViewController and its feature extensions
│   ├── Core/                      keyboard state and rules
│   │   ├── Clips/
│   │   ├── Dictation/
│   │   │   ├── DictationChange/
│   │   │   └── Standalone/
│   │   ├── Emoji/
│   │   ├── Feedback/
│   │   ├── Input/
│   │   ├── Prediction/
│   │   ├── Settings/
│   │   ├── Split/
│   │   ├── Text/
│   │   ├── Theme/
│   │   └── Transport/
│   └── Views/                     UIKit keyboard views
│       ├── Clips/
│       ├── Components/
│       └── Emoji/
├── KeyVox Transcription AU/       Transcription AU extension
│   ├── App/                       entry point, Audio Unit, composition root
│   └── Core/                      message channel, session
├── KeyVox Speak AU/               Speak AU extension
│   ├── App/                       entry point, Audio Unit
│   └── Core/                      message channel, synthesis service
├── KeyVox Share/                  share extension
│   ├── Base.lproj/
│   ├── ContentExtractor/
│   └── Views/
├── KeyVox Widget/                 Live Activity, Dynamic Island, stop-session intent
└── KeyVoxiOSTests/
    ├── App/
    │   ├── Integration/
    │   ├── KeyboardLanguages/
    │   └── KeyboardToolbar/
    ├── Core/
    │   ├── Audio/
    │   ├── Keyboard/
    │   ├── LocalRewriteModel/
    │   ├── ModelDownloader/
    │   ├── TTS/
    │   │   ├── SpeakAU/
    │   │   ├── TTSManager/
    │   │   └── TTSPlaybackCoordinator/
    │   └── Transcription/
    └── Views/
```

## Runtime Map

Each area lists where its code lives and which types own it. File-level behavior belongs in the code and in [`ENGINEERING.md`](ENGINEERING.md).

### App Lifecycle and Composition

- `KeyVox iOS/App/Lifecycle/`: the SwiftUI entry point (`KeyVoxApp`, in `KeyVoxiOSApp.swift`), `AppDelegate` (routes background `URLSession` events to the Dictation, Speak, or Vibes model manager), `AppSceneDelegate` (captures cold-launch URLs before the first render), and `AppFirstLaunchStore`.
- `KeyVox iOS/App/Composition/`: `AppServiceRegistry`, the main composition root; `SharedPaths` for App Group, cache, and install locations; `DictationLinguisticAnalyzer`.
- `KeyVox iOS/App/Routing/`: `KeyVoxURLRoute`, `KeyVoxURLRouter`, and `AppLaunchRouteStore` own `keyvoxios://` parsing and cold-launch route handoff.
- `KeyVox iOS/App/Shortcuts/`: the Toggle Dictation and Speak Anywhere App Intents, their coordinators (`ShortcutDictationCoordinator`, `ShortcutSpeakCoordinator`), the App Shortcuts provider, and the bundled-shortcut installers and setup controllers.
- `KeyVox iOS/App/AppUpdate/` with `app-update-policy.json`: App Store version lookup and the update prompt decision.
- `KeyVox iOS/App/AppReview/`: review-request policy, its persisted state, and the coordinator that schedules it.
- `KeyVox iOS/App/KeyVoxSpeak/`, `KeyVoxVibes/`, `Purchases/`: intro controllers, purchase and trial owners (`TTSPurchaseController`, `KeyVoxVibesPurchaseController`, `KeyVoxVibesTrialPolicy`), and the shared StoreKit layer (`StoreUnlockStore`); `SpeakClipboardReader` reads the clipboard for Speak.
- `KeyVox iOS/App/Promotions/`: maps `KeyVoxPromotions` campaigns to app screens and facts.
- `KeyVox iOS/App/Presentation/`: pure presentation rules shared across screens (Speak and Speak Anywhere flow rules, inline warnings, download sizes), full-screen cover reporting (`FullScreenCoverage`), and device facts (`AppDevice`, `AppHingePresence`, `AppActionButtonPresence`, `AppHomeIndicatorPresence`, `AppForegroundWindow`).
- `KeyVox iOS/App/Stats/` and `Feedback/`: `WeeklyWordStatsStore`, app haptics, and copy feedback.

### Onboarding and Root Routing

- `KeyVox iOS/Views/AppRootView.swift` routes between launch hold, return-to-host, the onboarding overlay, and the main app.
- `KeyVox iOS/App/Onboarding/`: `OnboardingStore` (persisted onboarding progress and launch flags), `OnboardingKeyboardTourState`, the keyboard access probe, microphone permission, network monitor, and `RuntimeFlags`.
- `KeyVox iOS/Views/Onboarding/` and `Tour/`: the onboarding screens and keyboard tour.
- `KeyVox iOS/Views/DictationShortcutSetup/`: the shortcut guide's step model (`DictationShortcutSetupPage`), pager, and video pages, shared by onboarding, Settings, and the Speak Anywhere steps.

### Shared State, IPC, and Settings

- `KeyVox iOS/App/Integration/`: `KeyVoxIPCBridge` (and `+Clips`) is the source of truth for App Group keys, files, and Darwin notifications between the app, keyboard, extensions, and widget; `KeyVoxLiveMeterFileWriter` writes the live meter file for it; `KeyVoxKeyboardBridge` is the app's command endpoint; `TranscriptionAUContract`, `SpeakAUContract`, and `SpeakAUFrameCoding` are the Audio Unit extension message contracts; `KeyVoxTTSRequest` is the share-extension playback handoff; keyboard warm-start policy and typing-memory location and reset live here too.
- `KeyVox iOS/App/iCloud/`: `AppSettingsStore` (app settings), `PageLookStore` (shared page look), `UserDefaultsKeys`, `KeyVoxPlaybackVoice`, and `CloudSyncCoordinator` and `WeeklyWordStatsCloudSync`, which sync settings and weekly stats through iCloud key-value storage.
- `KeyVox iOS/App/KeyboardLanguages/`: the app's view of the keyboard's typing languages and layouts, read from the typing package's catalog inside the keyboard extension.
- `KeyVox iOS/App/KeyboardToolbar/`: the toolbar layout model, its storage, the button catalog, the gallery's search and filters, New marks, and `KeyboardToolbarEditor`.
- `KeyVox iOS/App/LiveActivity/` and `KeyVox Widget/`: `KeyVoxSessionLiveActivityCoordinator` mirrors session state into the Live Activity; the widget's `EndSessionIntent` posts the disable-session notification.

### Scratch and Clips

- `../Packages/KeyVoxSync/`: the KeyVox database and its iCloud sync.
- `../Packages/KeyVoxClips/` includes `ClipFilter` for matching and `ClipFilterOptions` for available choices and reconciliation after changes.
- `KeyVox iOS/App/PageStorage/`: `AppDatabase` (the app's one handle on the database), `ScratchStore`, `ClipStore`, `TypingPauseSave`, which saves their typing once it pauses, and `ClipsKeyboardHandoff`, which writes the starred-clips snapshot for the keyboard.
- The app and keyboard share `KeyVox iOS/App/Clips/` for clip colors (`ClipColor.systemColor`), measurements (`ClipRowLook`), artwork selection (`ClipShape.assetName(filled:)`), and drawing (`ClipAssetImage`). They share `App/Page/` for the page typeface (`PageFont`).
- `KeyVox iOS/Views/Page/`: the shared full-screen page layer (presets, layout, editor, toolbar, look panel, drawer, and panel presentation).
- `KeyVox iOS/Views/Scratch/` and `Views/Clips/`: the Scratch page, the Clips drawer, which shows its clips with the keyboard's Clips drawer view (`ClipsDrawerGrid`), the clip editor, the Clip saved card, and the Add Clips to Your Keyboard button.
- `KeyVox iOS/App/ScratchClips/`: `ScratchClipsIntroController`, which decides when the Scratch and Clips introduction shows, `ScratchClipsGuidanceStore`, the four things remembered about that guidance, and `ScratchClipsOnboardingPreview`, the debug launch that walks through both as someone new. `KeyVox iOS/Views/ScratchClipsIntro/`: the introduction sheet, its page, and its wording.

### Model Installation and Recovery

- `KeyVox iOS/Core/Downloads/`: `ResumableDownloadTransport`, the shared foreground/background `URLSession` transport; `ResumableDownloadProgressStep`, the shared rule for when progress is worth saving; `ResumableDownloadResumeDataStore`, which keeps interrupted downloads continuable across retries and launches; and `ResumableDownloadLeftovers`, which removes abandoned partial files at launch.
- `KeyVox iOS/Core/ModelDownloader/`: `ModelManager` owns dictation model install state and recovery; `DictationModelCatalog`, `InstalledDictationModelLocator`, the background download coordinator, its persisted job, and background repair tasks.
- `KeyVox iOS/Core/LocalRewriteModel/`: `LocalRewriteModelManager` owns the Vibes base model's install, with its catalog, locator, manifest, and background download coordinator and job.
- `../Packages/KeyVoxModels/`: Whisper Base artifact identity and checksum verification.

### Copied Text Playback and PocketTTS

- `KeyVox iOS/Core/TTS/TTSManager/`: the copied-text playback owner (request lifecycle, preparation, replay, prewarm).
- `KeyVox iOS/Core/TTS/TTSPlaybackCoordinator/`: playback transport (startup runway, seeking, fades, loudness, audio session).
- `KeyVox iOS/Core/TTS/`: `PocketTTSModelManager` and its catalog, manifest, and background download coordinator and job; `PocketTTSEngine` over a `PocketTTSEngineRuntime`; `TTSReplayCache`, shareable audio, preview player, system now-playing, and `AudioModeCoordinator`, which arbitrates dictation against playback.
- `KeyVox iOS/Core/TTS/SpeakAU/` and `KeyVox Speak AU/`: the app's client for the Speak AU extension, the fallback to the in-process runtime, and the extension's message channel and synthesis service.
- `../Packages/KeyVoxTTS/`: the PocketTTS runtime and where its engine and voices come from.

### KeyVox Vibes and Style Rewrite

- `../Packages/KeyVoxStyleRewrite/`: style requests, chunk planning, the transformer, prompt-leak guard, output repair, and Chill formatting.
- `../Packages/KeyVoxLocalInference/` and `../Packages/KeyVoxVibesAdapters/`: llama.cpp inference and the bundled LoRA adapters.
- `KeyVox iOS/Core/StyleRewrite/`: `LocalRewriteInferenceService` (the cached model), `LocalStyleRewriteTextTransformer`, `StyleRewritePipelineCoordinator` (between the dictation pipeline and the rewrite), and `StyleRewriteLatestArtifactStore`.

### Audio and Transcription Runtime

- `../Packages/KeyVoxCore/`: `DictationPipeline`, `TranscriptionPostProcessor`, the Whisper and Parakeet services, and language normalization; `../Packages/KeyVoxWhisper/`, `KeyVoxParakeet/`, and `KeyVoxVoiceActivity/` sit under it.
- `KeyVox iOS/Core/Audio/`: `AudioRecorder` and its session, streaming, and stop pipeline; `StoppedCaptureProcessor`; `AudioCaptureTuning`; `CaptureAudioConverter`, which the keyboard and the Transcription AU extension also convert with.
- `KeyVox iOS/Core/Transcription/`: `TranscriptionManager`, the app's dictation owner, with its session lifecycle, interrupted-capture recovery, `SessionPolicy`, and typed command results.
- `KeyVox Transcription AU/`: `TranscriptionAUServiceRegistry` (the extension's composition root), the message channel, and `TranscriptionAUSession`, which runs one keyboard dictation; `TranscriptionAURestyle` runs keyboard restyles there.

### App UI

- `KeyVox iOS/Views/`: `MainTabView` and `ContainingAppTab` (tabs), `StyleTabView`, return-to-host screens, and notices.
- `HomeTabView/` and `HomeTabView/TTS/`: Home and the Speak card; `SpeakReader/`, `SpeakVoices/`, `SpeakAnywhereSetup/`, `KeyVoxSpeak/`: Speak surfaces.
- `KeyVoxVibes/`: the Vibes intro and unlock sheets.
- `SettingsTabView/`: Settings and its Dictation, Keyboard, Languages, and Speak screens, each with its own copy owner; `KeyboardToolbar/`: the Toolbar screen and Add a Button gallery.
- `DictionaryTabView/`, `LanguageList/`: the dictionary and the shared language list.
- `Components/` and `Components/App/`: shared app components (confirmations, download cards, prompts, tinted scroll view, transcript box, page indicator, readable width); `Components/SpeakMark/`: the Speak mark.

### Keyboard Extension

- `KeyVox Keyboard/App/`: `KeyboardViewController` is the top-level owner, split by feature (presentation lifecycle, typing, typing language, swipe, split, emoji, emoji search, Clips, accent key, rescued dictation); `KeyboardContainingAppLauncher` opens the app.
- `Core/Dictation/`: `KeyboardDictationController` (recording requests), `DictationChange/` (changes to the latest untouched dictation), `Standalone/` (dictation recorded in the keyboard and transcribed by the Transcription AU extension), and the rescued-dictation store.
- `Core/Transport/`: `KeyboardIPCManager` (the App Group and Darwin client), `KeyboardTTSController`, and transport display state.
- `Core/Input/`: text insertion (`KeyboardTextInputController`), shift state, held keys, delete repeat, word deletion, the cursor trackpad, the space-bar language slide, and the split gesture.
- `Core/Text/`: adapters from the document proxy to `KeyVoxTextComposition`.
- `Core/Split/`: split state, the split geometry and Apple's measured split (`KeyboardSplitGeometry`, `KeyboardSplitBottomRowGeometry`, `KeyboardSplitMeasuredFrames` in tests), and row plans.
- `Core/`: layout and display rules (`KeyboardKeysMode`, `KeyboardDisplay`, `KeyboardDisplayZoom`, `KeyboardSymbolLayout`, `KeyboardLetterRows`, `KeyboardLayoutGeometry`, `KeyboardStyle`), field keys and number pad, opening layout, toolbar mode and slot plan, installed-model status, and the key flip's timing (`KeyboardKeyFlipWave`).
- `Core/Settings/` and `Core/Feedback/`: `KeyboardAppSettingsStore` and keyboard haptics.
- `Views/`: `KeyboardRootView` (chrome and key grid), `Components/` (key grid, keys, touches, swipe trail, key flip, suggestion bar, popups, toolbar buttons, logo bar), and `FullAccessView`.

### Keyboard Typing and Predictions

- `../Packages/KeyVoxPredictiveKeyboard/`: `PredictiveTypingSession`, `PredictionComputer`, the typing languages and letter layouts, correction, suggestions, swipe decoding (`Swipe/`), personal vocabulary, typing memory, held-key characters, smart quotes, and web endings.
- `KeyVox Keyboard/Core/Prediction/`: `KeyboardPredictionCoordinator` and `KeyboardPredictionEngine` run the package on the keyboard's threads, and `KeyboardSpareEngines` keeps the engines between appearances; typing language, typing traits, personal vocabulary, and typing memory adapters.

### Keyboard Emoji and Clips

- `../Packages/KeyVoxEmoji/`: the catalog, search, Frequently Used ranking, and two-person tones.
- `KeyVox Keyboard/Core/Emoji/` and `Views/Emoji/`: indexes, persistence, panel state, geometry, the shared emoji renderer, and the emoji page, search, and pickers.
- `KeyVox Keyboard/Core/Clips/` contains `KeyboardStarredClipsStore`, snapshot conversion, and the shared drawer projection and layout rules (`KeyboardClipsDrawerContent+Filtering`, `KeyboardClipsDrawerLayout`, `KeyboardClipsDrawerFilterLayout`).
- `KeyVox Keyboard/Views/Clips/` contains the drawer shared with the app. `KeyboardClipsDrawerView+FilterReveal` handles the list gesture and the bar's opening and closing motion, `+Filtering` owns selection changes, and `+FilterFlip` uses `KeyboardKeyFlipWave` and `KeyboardKeyFlipTransition` for result changes. `KeyboardClipsDrawerFilterView` arranges `KeyboardClipsDrawerFilterButton` controls using the microphone position from `KeyboardToolbarLayout`, slides options a picker keeps to their new places with `KeyboardClipsDrawerFilterSlide`, uses `KeyboardClipsDrawerFilterCopy` and shares `ClipLookCopy` with the editor. `KeyboardClipsDrawerFilterButton` draws the Scratch control from the `keyvox-scratch-mark` and `keyvox-scratch-mark-outline` assets in the app's asset catalog, which the keyboard shares.

### Keyboard Themes

- `../Packages/KeyVoxKeyboardThemes/`: theme identifiers, the per-platform catalog, palettes, and swipe trail styles.
- `KeyVox Keyboard/Core/Theme/` and `Core/KeyboardStyle.swift`: the theme trait and palette-to-`UIColor` resolution.

### Shared Packages Outside the Keyboard

- `../Packages/KeyVoxLinguistics/`: the health-routed linguistic analyzer; the app bundles its portable resources.
- `../Packages/KeyVoxState/`, `KeyVoxPromotions/`, `KeyVoxTextComposition/`: shared observable state, promotion campaigns, and insertion composition policy.

### Tests

- `KeyVoxiOSTests/App/`, `Core/`, `Views/`: app tests, mirroring the source folders. `Support/` holds what they share, such as `waitUntil`, which waits for scheduled work by the state it leaves.
- Each package's `Tests/` folder holds its own tests.

## Change Tracking

- Update this file when iOS folder or area ownership, target boundaries, or top-level runtime flow changes.
- Use [`ENGINEERING.md`](ENGINEERING.md) for lifecycle rules, onboarding contracts, IPC details, session behavior, and operational/testing policy.
- These two docs are the maintained iOS source of truth in this repo today.
