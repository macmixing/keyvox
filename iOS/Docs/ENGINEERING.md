# KeyVox iOS Engineering Notes

This document captures the current implementation rules and maintainer-facing architecture for the iOS app, keyboard extension, Transcription AU extension, Speak AU extension, and widget extension.

**Last Updated: 2026-12-25**

## Design Philosophy

KeyVox iOS keeps the same trust model as the Mac app while adapting to iOS process boundaries:

- No hidden speech collection.
- No silent text insertion.
- No transcription logic inside the keyboard extension.

Speech stays local.
The containing app owns privileged work.
Shared state must stay explicit, deterministic, and recoverable.
The keyboard extension remains intentionally thin.
The Transcription AU extension runs the app's dictation pipeline for the keyboard and nothing else.
The Speak AU extension runs KeyVox Speak synthesis for the app and nothing else.
The widget extension remains presentation-only.
The share extension remains extraction and handoff only.
Convenience matters, but not more than predictable behavior.

## Target Boundaries

### Containing App

The containing app owns:

- onboarding state and routing
- Dictation Shortcut background coordination, installation, and guided setup presentation
- Speak Anywhere shortcut background coordination, installation, and setup steps
- app-owned haptics
- settings and iCloud sync
- model installation, validation, and recovery
- dictation model update eligibility and update-prompt actions
- local Vibes model installation, validation, bundled adapter lookup, and inference
- KeyVox Vibes AI download/delete/repair surfaces in Settings and Vibes Scene C
- copied-text playback voice installation and validation
- microphone capture and session warmth
- interrupted-capture recovery
- dictation pipeline ownership
- shared linguistic analyzer composition and portable fallback resource ownership
- shared model artifact metadata and file-integrity consumption
- promotion campaign composition and refresh ownership
- KeyVox Vibes style rewrite coordination
- keyboard-originated Vibes rewrite IPC handling
- copied-text TTS request ownership
- copied-text playback, replay, and pause/resume state
- hosting the Speak AU extension that synthesizes copied-text playback, and the in-process synthesis it falls back to
- playback-preparation progress
- weekly word stats
- App Store review-request eligibility and scheduling
- keyboard typing settings, the keyboard theme choice, and the reset of what the keyboard learned from typing
- Live Activity coordination
- the SwiftUI app shell

### Keyboard Extension

The keyboard extension owns:

- visible keyboard UI, including the letter, number, and symbol pages
- presentation-scoped keyboard view-tree lifecycle
- letter-page typing: shift state, field typing traits, suggestions, autocorrection, held-key characters, and delete repeat, hosted on the shared `KeyVoxPredictiveKeyboard` session
- the typing memory learned from the user's typing and its App Group file
- the emoji page, emoji search, suggestion-bar emoji, Frequently Used ranking state, and chosen skin tones, built on `KeyVoxEmoji`
- the Clips button and its drawer, which shows the starred clips and Scratch in the keys' place, types one on a tap, and reorders the starred clips and Scratch, built on `KeyVoxClips` and on the file the containing app hands over
- applying the saved keyboard theme's key colors, built on `KeyVoxKeyboardThemes`
- toolbar mode selection and warning presentation
- lightweight active-provider artifact inspection for missing-versus-repair warning state
- warm/cold launch handoff into the containing app
- dictation without the containing app when the app is neither warm nor in front: recording the microphone through a web view with nothing to see, and hosting the Transcription AU extension that turns the recording into text
- keyboard-owned copied-text speak control and transport state
- text insertion into host apps
- Vibes selection/status UI
- latest-insertion Vibes revert/restyle transport through the containing app while its session is running, and through the Transcription AU extension otherwise
- keyboard-only interaction helpers like trackpad mode, delete repeat, and haptics

The keyboard extension does **not** own:

- model lifecycle
- microphone permissions
- model downloads
- local Vibes model loading or inference
- KeyVox Vibes AI downloads, deletion, or repair
- dictionary logic
- transcription post-processing policy
- KeyVox Vibes style rewrite policy
- linguistic model loading or fallback resource ownership
- onboarding progression
- keyboard typing settings or keyboard theme persistence; it only reads the shared values the containing app writes
- prediction, correction, typing-memory, or emoji search and ranking rules, which belong to `KeyVoxPredictiveKeyboard` and `KeyVoxEmoji`

### Transcription AU Extension

The Transcription AU extension owns:

- running the shared dictation pipeline for a keyboard dictation made without the containing app: the selected provider, post-processing, the dictionary, and the KeyVox Vibes rewrite in the style the keyboard resolved
- the keyboard's long-press Vibes restyle of an inserted dictation while the containing app's session is not running
- loading the installed dictation and Vibes models in place from the App Group container
- publishing that dictation's transcript record, latest-dictation artifact, weekly word count, and successful-dictation time through the shared stores

The Transcription AU extension does **not** own:

- microphone capture; the keyboard sends it the audio
- model installation, validation, or repair
- settings, the KeyVox Vibes purchase and trial gate, or iCloud sync
- Live Activities; iOS refuses to start one from an extension
- any interface, although it is the UI kind of Audio Unit extension

### Speak AU Extension

The Speak AU extension owns:

- running PocketTTS synthesis for the containing app's copied-text playback out of the app's process, so synthesis keeps its speed while the app is in the background
- loading the installed Speak engine and voices in place from the App Group container, and warming up the selected voice
- running one request at a time and keeping its frames until the app polls for them
- freeing its models under memory pressure when no preparation is running and no request is still waiting for the app to read it to its end

The Speak AU extension does **not** own:

- playback, replay caching, or transport state; the app plays the frames it returns
- Speak engine or voice installation, validation, or repair
- settings, the copied-text playback gate, or the Speak Timeout; the app tells it when to unload
- the fallback; when the extension cannot go on, the app's own runtime synthesizes
- any interface, although it is the UI kind of Audio Unit extension

### Widget Extension

The widget extension owns:

- lock screen Live Activity rendering
- Dynamic Island rendering
- the stop-session App Intent

The widget extension does **not** own session policy, dictation state, or business logic beyond presenting the current mirrored session state.

### Share Extension

The share extension owns:

- extraction of directly shared text
- extraction of text from shared URLs and web payloads
- extraction of selectable text from shared PDFs with rendered-page OCR fallback
- OCR extraction for shared images
- staging a TTS request into App Group storage
- launching the containing app into the TTS route
- lightweight visual feedback while extraction is running

The share extension does **not** own:

- PocketTTS runtime initialization
- voice install validation
- synthesis
- playback state
- replay caching

## Platform and Target Requirements

- Supported deployment target: iOS 18.6 and newer for the app, keyboard, Transcription AU extension, Speak AU extension, widget, and tests.
- The app, keyboard, Transcription AU extension, Speak AU extension, share, widget, and test targets build for both iPhone and iPad (`TARGETED_DEVICE_FAMILY = "1,2"`). On iPad the containing app runs in a single window (`UIApplicationSupportsMultipleScenes = false`) in every orientation; on iPhone it stays portrait-only.
- KeyVox Vibes runs through the local Vibes model and LoRA adapter path, so it is supported on the app's iOS 18.6+ deployment target.
- The containing app declares:
  - `UIBackgroundModes = ["audio", "processing", "remote-notification"]`; `remote-notification` lets iCloud's silent pushes wake the app to sync Scratch and Clips
  - `BGTaskSchedulerPermittedIdentifiers = ["com.cueit.keyvox.model-download"]`
  - `com.apple.developer.background-tasks.continued-processing.inference`
  - URL scheme `keyvoxios`
  - the `inter-app-audio` entitlement, which the app needs to find the Speak AU extension's Audio Unit
  - the iCloud entitlements for Scratch and Clips sync: `com.apple.developer.icloud-services = ["CloudKit"]` and `com.apple.developer.icloud-container-identifiers = ["iCloud.com.cueit.keyvox"]`, with no iCloud container environment set, so Apple picks it from the signing: development-signed builds, Release ones included, use Development, and TestFlight and App Store builds use Production
  - `com.apple.developer.ubiquity-kvstore-identifier = $(TeamIdentifierPrefix)com.cueit.keyvox`, the macOS app's key-value store, so settings sync between iOS and Mac. iCloud then checks the container against the macOS app ID, so `iCloud.com.cueit.keyvox` is assigned, with CloudKit, to both the `com.cueit.keyvox.ios` and `com.cueit.keyvox` app IDs in the developer portal; without the macOS one, iCloud refuses sync with "Invalid bundle ID for container"
  - `aps-environment`, which iCloud's silent pushes need
- The keyboard extension declares:
  - `NSExtensionPointIdentifier = com.apple.keyboard-service`
  - `RequestsOpenAccess = true`
  - `NSMicrophoneUsageDescription`, localized in the keyboard's `InfoPlist.xcstrings`, which the web view's microphone capture requires; microphone permission itself stays the containing app's
  - the `inter-app-audio` entitlement, without which iOS hides other targets' Audio Units from the keyboard
- The Transcription AU extension declares:
  - `NSExtensionPointIdentifier = com.apple.AudioUnit-UI`, the kind of Audio Unit extension iOS runs without a hard memory ceiling; the plain `com.apple.AudioUnit` kind is capped below what the dictation and Vibes models need
  - one `aufx` Audio Component, subtype `kvta`, manufacturer `KVox`, matched by `TranscriptionAUContract.componentDescription`
- The Speak AU extension declares:
  - `NSExtensionPointIdentifier = com.apple.AudioUnit-UI`, the kind of Audio Unit extension iOS runs without the plain kind's memory ceiling
  - one `augn` Audio Component, subtype `kvsp`, manufacturer `KVox`, matched by `SpeakAUContract.componentDescription`
- The share extension declares:
  - `NSExtensionPointIdentifier = com.apple.share-services`
- Both the app and keyboard extension require the App Group entitlement:
  - `group.com.cueit.keyvox`
- The share extension, the Transcription AU extension, and the Speak AU extension also require the App Group entitlement:
  - `group.com.cueit.keyvox`
- The widget target also depends on the shared code/project wiring needed for ActivityKit and the shared App Group-backed session state.
- The app, keyboard, Transcription AU extension, Speak AU extension, share, and widget targets each ship a `PrivacyInfo.xcprivacy` declaring no tracking and no collected data, with required-reason entries only for the APIs that target uses: UserDefaults in all six, file timestamps in the app and keyboard, disk space in the app, and system boot time in the keyboard. The app's privacy manifest is not a member of the unit test target.
- Among the shipping targets, only the keyboard extension links `KeyVoxPredictiveKeyboard` and `KeyVoxEmoji`.
- `KeyVoxClips` is linked by the containing app, which owns the clips, and the keyboard extension, whose Clips drawer reads the starred-clips snapshot and reorders it.
- Among the shipping targets, only the containing app links `KeyVoxSync`; no extension opens the KeyVox database. The unit test target links it too.
- The app and keyboard extension compile the same Clips and page files in `KeyVox iOS/App/`. `Clips/ClipShape+Asset.swift` selects the filled or outlined artwork, and `Clips/ClipAssetImage.swift` draws it at the final size and color. Both targets use `Clips/ClipColor+SystemColor.swift`, `Clips/ClipRowLook.swift`, and `Page/PageFont.swift` for colors, measurements, and typefaces. They read and write the same handoff through `Integration/KeyVoxIPCBridge+Clips.swift`.
- `KeyVoxKeyboardThemes` is linked by the containing app, which stores the theme choice and draws its pictures of the keyboard toolbar from it, and the keyboard extension, which colors its keys from it. The Transcription AU extension links it only because it compiles `AppSettingsStore` for the saved dictation settings.
- The containing app compiles the keyboard extension's style files (`Core/KeyboardStyle.swift`, `Core/KeyboardTypography.swift`, `Core/Theme/KeyboardThemeTrait.swift`, `Core/Theme/KeyboardThemeColor+UIKit.swift`) and shared components (`Core/KeyboardKeyFlipWave.swift`, `Views/Components/KeyboardKeyFlipTransition.swift`, `Views/Components/KeyboardRoundedBorderRenderer.swift`).
- Both targets compile the drawer rules in `Core/Clips/` (`KeyboardClipsDrawerLayout`, `KeyboardClipsDrawerContent+Filtering`, `KeyboardClipsDrawerFilterLayout`) and the shared files in `Views/Clips/` (`KeyboardClipsDrawerView` with `+Grow`, `+Reorder`, `+Swipe`, `+Filtering`, `+FilterReveal`, and `+FilterFlip`, plus `KeyboardClipsDrawerTileView`, `KeyboardClipsDrawerAutoscroll`, `KeyboardClipsDrawerFilterView`, `KeyboardClipsDrawerFilterButton`, `KeyboardClipsDrawerFilterSlide`, `KeyboardClipsDrawerFilterCopy`, and `ClipLookCopy`). The editor uses the same look names as the filters.
- The shared toolbar files in `KeyVox iOS/App/KeyboardToolbar/` (`KeyboardToolbarButton`, `KeyboardToolbarLayout` with its `+Moves` and `+Placement` rules, and `KeyboardToolbarLayoutStorage`) are compiled by the containing app and the keyboard extension. The Transcription AU extension compiles the button, layout, and storage files only because it compiles `AppSettingsStore`.
- The Speak AU extension links only `KeyVoxTTS` and `KeyVoxLinguistics`.

## Composition Root

`AppServiceRegistry` is the only sanctioned composition root for the containing app.

It builds and wires:

- `DictionaryStore`
- `AppSettingsStore`
- `PageLookStore`
- `OnboardingStore`
- `AppFirstLaunchStore`
- `AppReviewRequestStore`
- `AppReviewRequestCoordinator`
- `DictationShortcutSetupIntroController`
- `WeeklyWordStatsStore`
- `AppTabRouter`
- `ScratchClipsGuidanceStore`
- `ScratchClipsIntroController`
- `AppDatabase`
- `ScratchStore`
- `ClipStore`
- `ClipsKeyboardHandoff`
- `AppHaptics`
- `WhisperService`
- `ParakeetService`
- the shared health-routed linguistic analyzer
- `SwitchableDictationProvider`
- `TranscriptionPostProcessor`
- `ModelManager`
- `LocalRewriteModelManager`
- `LocalRewriteInferenceService`
- `LocalStyleRewriteTextTransformer`
- `KeyVoxKeyboardBridge`
- `TranscriptionManager`
- `ShortcutDictationCoordinator`
- `ShortcutSpeakCoordinator`
- `StyleRewritePipelineCoordinator`
- `StyleRewriteLatestArtifactStore`
- `TTSPreviewPlayer`
- `PocketTTSEngine`
- `PocketTTSModelManager`
- `TTSPurchaseController`
- `KeyVoxSpeakIntroController`
- `KeyVoxVibesPurchaseController`
- `KeyVoxVibesIntroController`
- `TTSPlaybackCoordinator`
- `TTSManager`
- `AudioModeCoordinator`
- `AppUpdateCoordinator`
- `CloudSyncCoordinator`
- `WeeklyWordStatsCloudSync`
- `KeyVoxSessionLiveActivityCoordinator`
- `KeyVoxURLRouter`
- `PromotionCenter`

Service ownership rules:

- Managers own runtime state.
- Views present state and call actions, but do not become alternate sources of truth.
- IPC contracts remain centralized in `KeyVoxIPCBridge`.
- Haptic-emission policy stays app-owned; pure decision helpers decide when feedback should fire, and `AppHaptics` owns the UIKit bridge.
- `AppServiceRegistry` wires KeyVox Vibes into `TranscriptionManager` through narrow callbacks for output transformation, latest-artifact recording, prewarm, and prewarm release. It also wires keyboard style rewrite IPC into the same app-owned local inference path. The app owns branded feature lifecycle and model runtime ownership; the packages own reusable transform and local inference mechanics.
- `AppServiceRegistry` wires PocketTTS services and normalizes voice selection, and builds `PocketTTSEngine` on `FallbackPocketTTSEngineRuntime`: synthesis in the Speak AU extension through `SpeakAUPocketTTSRuntime`, with `InProcessPocketTTSEngineRuntime` as its fallback. It must not prewarm the PocketTTS runtime itself; `TTSManager` owns runtime prewarm, load, and unload.
- `AppServiceRegistry` sets the active dictation provider without loading its model; `TranscriptionManager` starts loading it when a recording starts, so it loads while the user speaks, and unloads it once the session has ended and nothing is being transcribed, including after a capture whose monitoring was released before transcription finished.
- `AppServiceRegistry` applies `AppSettingsStore.whisperDictationLanguage` when creating `WhisperService` and keeps later device-local selection changes synchronized with the service.
- `AppServiceRegistry` creates one health-routed linguistic analyzer through `DictationLinguisticAnalyzer`, the factory the Transcription AU and Speak AU extensions also use, and injects that same instance into Whisper continuation analysis, transcription post-processing, KeyVox Vibes output repair, and PocketTTS chunk planning.
- `AppServiceRegistry` creates `PromotionCenter` with the iOS audience, the screens and facts the app reports, current app version, App Group defaults, and the runtime-selected bundled or remote manifest source.
- `AppServiceRegistry` creates `OnboardingStore` with the launch's protected-data availability and passes `CloudSyncCoordinator` an existing-installation signal that is true while onboarding state is unresolved, so a launch that cannot read protected data is never treated as a fresh dictionary install.

### Transcription AU Extension Composition

`TranscriptionAUServiceRegistry` is the composition root for the Transcription AU extension's process. It builds, on the models, dictionary, and settings in the App Group container:

- `DictionaryStore`, read again at the start of every dictation because the app can change the dictionary while the extension's process lives
- `WhisperService` and `ParakeetService` on `InstalledDictationModelLocator`
- the shared health-routed linguistic analyzer
- `SwitchableDictationProvider`
- `TranscriptionPostProcessor`
- `LocalRewriteInferenceService` on `InstalledLocalRewriteModelLocator`
- `LocalStyleRewriteTextTransformer`
- `StyleRewritePipelineCoordinator`
- `StyleRewriteLatestArtifactStore`

Rules:

- The app and the extension run one implementation. The extension target compiles the app's own source files for capture accumulation, stop-time processing, model lookup, settings resolution, style rewrite, latest-artifact storage, weekly word stats, and review-request state; nothing is copied.
- Capture tuning is `AudioCaptureTuning`, shared by `AudioRecorder`, the keyboard, and the extension.
- Saved dictation settings are read through `AppSettingsStore`'s static resolvers. The extension never creates an `AppSettingsStore`, whose initializer normalizes and writes settings.
- The Vibe for a dictation is the style the keyboard sends with it, which `KeyboardAppSettingsStore` already resolved against the purchase, the trial, and the installed model. The extension holds no copy of that gate. The keyboard sends it at `begin`, where it warms up the Vibes model, and again at `finish`, where it replaces the first one for the rewrite, so a Vibe changed during the dictation applies as it does in the containing app, which reads the Vibe when it processes the text.
- Building `TranscriptionPostProcessor` loads its language data, which is slow, so the registry builds it off the main thread while the user speaks and the pipeline waits for it.
- `TranscriptionAUSession` mirrors `TranscriptionManager`'s stop sequence: empty capture, model availability, provider warmup, dictionary hint gate, `DictationPipeline.run`, latest-artifact recording, Vibes release, transcript publishing.
- The active provider is replaced only when the saved selection changes; replacing it unloads the loaded model.
- The extension's process outlives a dismissed keyboard, so the keyboard's `releaseModels` message unloads both dictation models when it goes away.

### Speak AU Extension Composition

The Speak AU extension has no service registry. `SpeakAUSynthesisService.shared` owns the process's one `KeyVoxPocketTTSRuntime`, and the `SpeakAU` Audio Unit's message channel, `SpeakAUMessageChannel`, turns the app's messages into its calls.

Rules:

- The app and the extension run one implementation. The extension target compiles the app's own `SpeakAUContract`, `SpeakAUFrameCoding`, and `DictationLinguisticAnalyzer`; nothing is copied.
- The runtime is made for the engine folder the app sends, and made again when that folder changes.
- Messages arrive on the message channel's own threads and a long poll holds its thread, so every state change happens under one lock. An unload bumps a generation, so a preparation started before it cannot report into the state after it.

### Linguistic Analysis Routing Contract

- `LinguisticAnalyzerFactory.healthRouted` composes the native analyzer as the primary provider and resolves the portable analyzer lazily from the containing app bundle only after native analysis is proven unhealthy.
- Health evaluation is based on the caller's requested UTF-16 range and requested features. Invalid token ranges, missing requested word boundaries, unavailable semantic features, missing grammatical-role evidence, and missing lemma evidence are unhealthy results.
- A valid result for a punctuation-only requested range is inconclusive, not unhealthy; lexical content elsewhere in the same string must not force fallback for that subrange.
- Healthy native results stay on the native path. Inconclusive results are returned unchanged. Once a language produces an unhealthy result and a matching fallback is available, that analyzer instance retains the fallback route for the normalized language.
- The bundled portable analyzer is currently configured for English. Its configured language and each request language are normalized before comparison; a missing or different request language cannot select that fallback.
- Provider selection emits one concise `[KVXLinguistics]` diagnostic for the resolved route and reason. Fallback resource-load failures remain explicit and leave the primary result in place.
- The containing app bundles `averaged-perceptron-tagger-eng` and `wordnet-3.0` and supplies `Bundle.main.resourceURL` to the factory. The Transcription AU and Speak AU extensions supply the containing app's bundle, two levels above their own, so the resources ship once. The keyboard extension neither bundles nor loads those resources.
- `DictationPipeline` carries the provider-reported language code into text-processing context and the final result. KeyVox Vibes requests and latest-utterance artifacts preserve that code for initial and later rewrites.
- Keyboard-originated Vibes rewrites send the saved dictation language through `KeyVoxStyleRewriteIPCRequest`; the containing app performs the analysis and model-backed rewrite while its session is running, and the Transcription AU extension performs it otherwise.
- PocketTTS uses the language capability declared by its installed model metadata. The current Speak model declares English independently of the user's dictation-language preference.

### Containing App Source Layout

`KeyVox iOS/App/` is grouped by responsibility so the composition root stays readable:

- `Lifecycle/` owns the app entry point plus UIKit delegate bridges.
- `Composition/` owns `AppServiceRegistry` and shared rooted path helpers.
- `Routing/` owns cold-launch URL capture and route parsing/dispatch.
- `Integration/` owns App Group and keyboard-bridge contracts, including the keyboard typing-memory file location and its app-side reset, and the Speak AU extension's message contract and frame encoding.
- `AppReview/` owns StoreKit review-request eligibility, persisted review dates, and delayed request scheduling.
- `Feedback/` owns app-scoped haptics and copy-feedback interaction state.
- `LiveActivity/` owns the ActivityKit mirror layer.
- `KeyVoxSpeak/` owns the post-onboarding intro controller and copied-text playback purchase gate.
- `KeyVoxVibes/` owns the post-onboarding intro controller, shared local trial policy, trial time formatting, local trial state, and purchase gate for KeyVox Vibes.
- `Purchases/` owns shared StoreKit non-consumable plumbing used by app-owned purchase controllers.
- `Stats/` owns app-local weekly usage aggregation.
- `Onboarding/` owns full onboarding route state and prerequisites.
- `Shortcuts/` owns background dictation and Speak Anywhere intent coordination, signed-workflow installation handoffs for both bundled shortcuts, system Settings opening, the Speak Anywhere setup steps' actions, and one-time Dictation Shortcut introduction state.
- `iCloud/` and `AppUpdate/` remain isolated feature folders.

### Shared Package Infrastructure

- `KeyVoxModels.WhisperBaseModelArtifact` owns the shared Whisper Base revision, filename, download URL, and SHA-256 value. The iOS model catalog adds its host-owned install layout and Core ML encoder artifact.
- `KeyVoxModels.ModelFileIntegrity` performs streaming checksum verification with byte progress while `ModelManager` remains the owner of download, staging, validation, and installation state.
- `KeyVoxState` provides the observable-state vocabulary used by `WhisperService`, `ParakeetService`, `DictionaryStore`, and `PromotionCenter`. On Apple platforms it maps directly to Combine's `Published` and `ObservableObject`, preserving existing app observation behavior.
- `KeyVoxVoiceActivity` owns the shared Silero resource, analyzer protocol, standard configuration, actor-isolated detector, and speech-segment result types. Provider services decide how those results affect their own decode paths.
- `KeyVoxWhisper` owns low-level Whisper context, parameters and request snapshots, compute policy, encoder configuration, segments, and language metadata. It consumes the shared speech runtime rather than owning VAD resources.
- `KeyVoxParakeet` exposes a backend contract while the iOS app continues to use its Core ML backend.
- `KeyVoxCoreResources` loads Core’s file-type resources. The app, keyboard and Transcription AU receive the English lexicon and phonetic encoder through Core’s dependency on `KeyVoxPronunciation` in `KeyVoxLinguistics`. Each product uses its own SwiftPM resource bundle.
- `KeyVoxPredictiveKeyboard` owns UI-independent typing prediction and correction for each bundled typing language: the bundled AOSP LatinIME native target with KeyVox ranking, swipe typing's model inference, word search, and tap-versus-swipe gate, each language's bundled data and rules in its own `PredictiveData/<language>` folder, read as a `TypingLanguage`, Apple's letter layouts in `PredictiveData/letter_layouts`, read as a `LetterKeyLayout`, or as a `LetterKeyLayoutFile` of the `KeyVoxTypingLanguageCatalog` product by a host that does not type, `PredictiveTypingSession`, `PredictionComputer`, personal vocabulary, typing memory and its file format, held-key characters and popup layout, and smart quotes. The keyboard host supplies touches, key geometry, document text, and storage locations, and applies the `TextEdit` values the session returns.
- `KeyVoxEmoji` owns the UI-independent emoji catalog, search, suggestion-bar emoji by word, Frequently Used ranking, and two-person skin tones, with bundled data. The keyboard host decides which emoji the system can draw and owns persistence and presentation.
- `KeyVoxKeyboardThemes` owns the UI-independent theme identifiers, saved-value fallback to the KeyVox theme, the per-platform theme catalog, and each theme's light and dark key palette as platform-neutral color values. Hosts store the choice and turn palette colors into platform colors.

`KeyVox iOS/Core/` owns app runtime services that are not view or composition concerns:

- `Downloads/` owns the reusable foreground/background transfer mechanism: paired sessions, task identity, resume data and its storage, lifecycle transition serialization, and raw transport callbacks. It must remain independent of any model family’s catalog, persisted job schema, install paths, retry policy, scheduling policy, or finalization.
- `ModelDownloader/` owns dictation model install, validation, recovery, and background download behavior.
- `LocalRewriteModel/` owns the Vibes rewrite base model catalog, foreground install state, manifest validation, SHA-256 checks, bundled adapter lookup, and installed-model invalidation. `InstalledLocalRewriteModelLocator` is the one place that finds the installed model and adapters; the manager and the Transcription AU extension both use it.
- `StyleRewrite/` owns the app adapter from dictation output and keyboard IPC requests into the reusable style rewrite and local inference packages.
- `TTS/SpeakAU/` owns hosting the Speak AU extension and the fallback from it to the app's own PocketTTS runtime.
- `TTS/`, `Audio/`, and `Transcription/` remain isolated by runtime domain.

`Views/Components/ModelUpdatePrompt.swift` owns only the Parakeet artifact-update prompt presentation and its Download/Later callbacks. Model version policy, readiness, and install work remain with the model-management layer.

## Root Routing and Onboarding Contract

`AppRootView` is the top-level route owner.

Current root behavior:

- hold on a neutral background until the initial launch context is resolved and `OnboardingStore` has resolved its persisted state
- show `ReturnToHostView` only when onboarding is not being suppressed and a cold start route or explicit return-to-host presentation is active
- allow `ReturnToHostView` to dismiss itself back to the Home surface without tearing down the underlying app route or session owner
- keep the main tab shell mounted whenever the app is in the onboarding-or-main path
- layer onboarding on top of the main shell when `OnboardingStore.shouldShowOnboarding` is `true`
- `ReturnToHostView` may appear only when onboarding is not being suppressed by the onboarding store for the current launch
- a cold `keyvoxios://record/start` launch may preselect `ReturnToHostView` before the first real SwiftUI route render
- the one-time existing-user Dictation Shortcut guide may appear only while the resolved root destination is truly `.main`, after previously completed onboarding, and never during the launch that just completed onboarding
- the post-onboarding `KeyVoxSpeakIntroSheetView` may appear only while the resolved root destination is truly `.main`, and must never interrupt onboarding or `ReturnToHostView`
- the one-time faster-Speak sheet uses the same Speak intro slot, delay, and guards; its audience is settled once, at the first launch of this version (`AppServiceRegistry` asks `KeyVoxSpeakIntroController.settleOneTimeSheetAudiences` as soon as the Speak engine's install state is known): only people who already saw the Speak intro or used Speak and have the shared Speak engine installed then can see it, and everyone else, a new install included, is marked as having seen it; it then appears until it, or any Speak presentation that includes the Speak Anywhere steps, is finished or dismissed; it opens on the faster page, which also says Speak works anywhere, and continues through the Speak Anywhere steps
- the one-time Speak re-invite uses the same Speak intro slot, delay, and guards, after the full intro and the faster-Speak sheet; its audience is settled once, at that same first launch, by `KeyVoxSpeakReinvitePolicy`: people who had seen the Speak intro, did not have the shared Speak engine installed, and first opened KeyVox at least four weeks earlier (`AppFirstLaunchStore`); everyone else, a new install included, is marked as having seen it; it then appears until it, or any Speak presentation that includes the Speak Anywhere steps, is finished or dismissed, and never while the Speak engine is installed; `IntroPresentation.reinvite` opens on the faster page so it never starts like the intro people already saw, then shows Scene A's voice preview only to people who never used Speak, then the setup page and the Speak Anywhere steps
- the Speak intro, the faster-Speak sheet, and the re-invite show the Speak Anywhere steps after Speak's own pages, so Try It is their last page, and leave the paste page out; help presentations never show the steps, and the KeyVox Speak settings screen opens them on their own (see Speak Anywhere Setup Contract)
- the Speak paste page is the only page of the one-time paste sheet and the last page of every Speak help presentation once iOS has asked to paste during a Speak read (the paste sheet is waiting for KeyVox to go to the background, is due, or has been seen), since only then does KeyVox's page in Settings show Paste from Other Apps; before that, help presentations leave it out; it plays the bundled `Resources/KeyVoxSpeak/PasteFromOtherApps.mov`, and its bottom button opens KeyVox's page in Settings the way the Enable Keyboard screen does, then, after the user comes back, becomes Next where a page follows it and the sheet's finishing action where it is last
- iOS shows Paste from Other Apps on KeyVox's page in Settings only after KeyVox has asked to paste, and it asks only when KeyVox, in the foreground, reads text copied in another app while Paste from Other Apps is set to Ask, never when the Speak Anywhere shortcut reads the clipboard; so the paste sheet (`IntroPresentation.pasteSetup`) waits for a read iOS asked about: `SpeakClipboardReader` reports a Speak read of text copied while KeyVox was away that lasts at least `SpeakClipboardReader.pastePromptMinimumReadDuration` (half a second), because iOS holds the read until the person answers its paste pop-up while a read without the pop-up returns in milliseconds, so people who already allow pasting never see the sheet; the sheet becomes due when KeyVox next goes to the background, and it appears once, through the Speak intro slot and delay, on the first later activation that reaches the Speak intro controller, checked before the intro's own conditions and held back while onboarding or `ReturnToHostView` shows, and while a Speak under way has not yet shown the check mark that says it can keep going in the background; Speak starting never closes it
- a Speak sheet's finishing action, on whichever page is last, waits for the selected voice while the sheet includes setup
- the one-time Scratch and Clips introduction (`ScratchClipsIntroSheetView`) comes first among the automatic introductions and may appear only while the resolved root destination is truly `.main` with onboarding complete, in a visit no route brought and nothing else has (see Existing-User Introduction Contract)
- an unhandled Dictation Shortcut guide has automatic-presentation priority over KeyVox Vibes and KeyVox Speak; presenting or browsing the guide defers those lower-priority introductions to a later eligible launch
- app update prompts may appear only while the resolved root destination is truly `.main`, and must never interrupt launch hold, onboarding, or `ReturnToHostView`
- the KeyVox Speak setup and KeyVox Vibes sheet URL routes are ignored while onboarding is showing

### Main Tab Shell Rules

- `MainTabView`'s `TabView` is the outermost navigation container; each tab owns its own `NavigationStack`, and no `NavigationStack` may wrap the `TabView`. A tab bar nested inside a navigation stack does not move into the side column when an iPhone Duo unfolds.
- each tab root carries its own title, the Home-only toolbar from `AppToolbarContent`, and the edge-swipe tab-switch areas, so a pushed screen covers the swipe areas and keeps the system back swipe
- the Settings stack's path is `MainTabView` view state holding `SettingsDestination` values; leaving the Settings tab clears it, and it resets whenever the tab shell is rebuilt (for example after `ReturnToHostView`), so returning to Settings shows its root list
- the Settings `NavigationStack` carries `AppTheme.screenBackground` behind it; iOS rounds a page's corners while it slides during a push or pop, and without that background the tab's own system-background view shows through as black corners in dark mode
- SwiftUI keeps Home in its window, still drawn, under a full-screen cover and tells it nothing. Each cover Home presents (Scratch and the Speak reader) reports through `reportsCoverage(to:)` from the end of its opening animation to the start of its closing one, `AppTabRouter.isHomeCovered` holds that, and `AppToolbarContent` passes it to the toolbar logo; a new cover on Home needs the same modifier

### Onboarding Store Rules

`OnboardingStore` owns:

- `hasCompletedOnboarding`
- `hasCompletedWelcomeScreen`
- `hasCompletedLanguageSelection`
- `onboardingDictationLanguage`
- `isForceOnboardingLaunch`
- `isForceDictationShortcutSetupLaunch`
- `hasPendingKeyboardTour`
- `hasPendingDictationShortcutSetup`
- `hasPendingKeyboardLanguageSetup`
- `hasPassedWelcomeScreenThisLaunch`
- `hasPassedLanguageSelectionThisLaunch`
- `isPendingKeyboardTourRouteArmed`
- `isIgnoringPersistedPendingKeyboardTourThisLaunch`
- `hasCompletedOnboardingThisLaunch`
- `hasResolvedPersistentState`

Rules:

- persisted onboarding state is resolved at launch when protected data is available or a completion value can already be read; otherwise the root view holds until the app reports protected data available on a scene-phase change or the protected-data notification
- resolving deferred state rereads every persisted onboarding value without writing those values back to defaults
- the onboarding language value is persisted separately from language-step completion so returning from setup restores the exact prior selection
- entering the guided Shortcut flow records a pending Shortcut setup route; leaving the guide forward replaces it with the pending keyboard language step, and continuing from that step replaces it with the pending keyboard-tour handoff
- going back moves the pending route one step: from keyboard enablement to the keyboard language step, and from the keyboard language step to the Shortcut guide
- completing onboarding clears every pending route and marks the Dictation Shortcut introduction handled so a new user is not shown the same guide again after onboarding
- forced Dictation Shortcut setup enters that route directly without replaying welcome or language selection

### Runtime Flags

The supported runtime flags are:

- `KEYVOX_FORCE_ONBOARDING`
- `KEYVOX_FORCE_DICTATION_SHORTCUT_SETUP`
- `KEYVOX_BYPASS_TTS_FREE_SPEAK_LIMIT`
- `KEYVOX_FORCE_KEYVOX_SPEAK_INTRO`
- `KEYVOX_FORCE_KEYVOX_SPEAK_FASTER_INTRO`
- `KEYVOX_FORCE_KEYVOX_SPEAK_REINVITE_NEVER_USED`
- `KEYVOX_FORCE_KEYVOX_SPEAK_REINVITE_USED_BEFORE`
- `KEYVOX_FORCE_TTS_REGENERATION`
- `KEYVOX_BYPASS_VIBES_TRIAL`
- `KEYVOX_VIBES_TRIAL_DURATION_SECONDS`
- `KEYVOX_RESET_VIBES_TRIAL`
- `KEYVOX_FORCE_KEYVOX_VIBES_INTRO`
- `KEYVOX_USE_LOCAL_PROMOTION_MANIFEST`
- `KEYVOX_PROMOTION_PREVIEW_CAMPAIGN_ID`
- `KEYVOX_PROMOTION_SHOW_USED`
- `KEYVOX_PROMOTION_RESET_USED`
- `KEYVOX_FORCE_FRESH_DICTIONARY_INSTALL`
- `KEYVOX_FORCE_SCRATCH_CLIPS_ONBOARDING`

### Force Onboarding Runtime Flag

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- a cold launch with the flag set must always begin at the welcome screen
- the flag must still allow in-launch progression through the flow
- persisted onboarding completion must not block the forced flow
- stale persisted keyboard-tour handoff state must not skip setup during a forced run

### Dictation Shortcut Setup Runtime Flag

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- `KEYVOX_FORCE_DICTATION_SHORTCUT_SETUP` launches directly into the guided Shortcut/Action Button flow
- it bypasses welcome and language selection for that launch without changing the user's stored language
- completing or returning from the forced guide clears the forced route through `OnboardingStore`

The promotion flags are debug presentation tools: `KEYVOX_USE_LOCAL_PROMOTION_MANIFEST` selects the bundled local manifest, while `KEYVOX_PROMOTION_PREVIEW_CAMPAIGN_ID` selects a non-empty campaign identifier. `KEYVOX_PROMOTION_SHOW_USED` shows campaigns whose button was used without forgetting that they were, and `KEYVOX_PROMOTION_RESET_USED` forgets that the campaigns it names, separated by commas, or `all` of them, were used. Production builds ignore all four values.

`KEYVOX_FORCE_FRESH_DICTIONARY_INSTALL` accepts the same truthy values in debug builds and makes `CloudSyncCoordinator` bootstrap the dictionary as a fresh install by seeding the initial `KeyVox` entry into the local entries. Production builds ignore it.

`KEYVOX_FORCE_SCRATCH_CLIPS_ONBOARDING` accepts the same truthy values in debug builds and makes the launch walk through Scratch and Clips as someone new to them (`ScratchClipsOnboardingPreview`). For that launch `ScratchStore` and `ClipStore` use an empty database in the app's temporary folder that iCloud does not sync, `ScratchClipsGuidanceStore` reads and writes a defaults suite cleared at launch, and Clips is removed from the keyboard toolbar layout through `AppSettingsStore`, a real layout change that is saved and synced. The App Group database and the guidance keys are not opened. `ClipsKeyboardHandoff` writes the walk-through's clips to the keyboard's file as usual, so the keyboard shows them until a launch without the flag writes the person's own again. The order the keyboard had left for the person's own clips is set aside when the walk-through begins and given back on the next launch without the flag, which also drops any order left for a walk-through's clips. Production builds ignore the flag.

### TTS Free-Speak Bypass Runtime Flag

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- the flag bypasses the phase-one limit of two free new copied-text playback generations per local calendar day
- the flag is for development and testing only and must not change production monetization policy
- the flag only applies to new PocketTTS generation gating and does not change replay behavior
- `TTSManager` still consumes a free speak only after a new PocketTTS generation has actually started, but no use is consumed while the bypass flag is enabled

### KeyVox Speak Intro Runtime Flag

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- `KEYVOX_FORCE_KEYVOX_SPEAK_INTRO` forces the full post-onboarding KeyVox Speak intro, the sheet a new user sees, to present for development and design work: Speak's own pages, the Speak Anywhere steps the device shows before Try It, then Try It
- the flag does not change the underlying seen-state or feature-used suppression rules for production behavior
- the intro still routes through the main app surface and must not appear over onboarding or `ReturnToHostView`

### KeyVox Speak Faster Intro Runtime Flag

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- `KEYVOX_FORCE_KEYVOX_SPEAK_FASTER_INTRO` forces the sheet people who already had Speak see once to present for development and design work: the faster page, the Speak Anywhere steps the device shows before Try It, then Try It
- it presents for anyone, whether or not they have seen the Speak intro, used Speak, or installed the Speak engine
- when `KEYVOX_FORCE_KEYVOX_SPEAK_INTRO` is also set, the full intro is the one presented
- it takes the forced full intro's path: the sheet still routes through the main app surface, must not appear over onboarding or `ReturnToHostView`, and never replaces the pages of a Speak sheet that is already open
- the `KeyVox iOS DEBUG` scheme lists it with the other flags, turned off

### KeyVox Speak Re-invite Runtime Flags

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- `KEYVOX_FORCE_KEYVOX_SPEAK_REINVITE_NEVER_USED` forces the re-invite people who never used Speak see once to present for development and design work: the faster page, Scene A's voice preview, the setup page, the Speak Anywhere steps the device shows before Try It, then Try It
- `KEYVOX_FORCE_KEYVOX_SPEAK_REINVITE_USED_BEFORE` forces the re-invite people who used Speak before see once: the same pages without Scene A
- they present for anyone, whatever the person has seen, used, or installed, and leave the re-invite's settled audience as it was
- when the full-intro or faster-intro flag is also set, that sheet is the one presented, and the never-used re-invite wins over the used-before one
- they take the forced full intro's path: the sheet still routes through the main app surface, must not appear over onboarding or `ReturnToHostView`, and never replaces the pages of a Speak sheet that is already open
- the `KeyVox iOS DEBUG` scheme lists them with the other flags, turned off

### TTS Force-Regeneration Runtime Flag

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- `KEYVOX_FORCE_TTS_REGENERATION` asks `TTSManager` to generate a fresh copied-text playback request even when the request text matches the replayable cached transcript
- the flag is for development and debugging only
- the flag must not change entitlement, free-speak consumption, replay-cache persistence, pause/resume, or playback ownership rules

### KeyVox Vibes Trial Bypass Runtime Flag

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- `KEYVOX_BYPASS_VIBES_TRIAL` bypasses the Vibes trial/unlock gate in debug builds
- the flag allows the app and keyboard extension to use Vibes without starting the local 72-hour trial
- the flag must not change production monetization policy
- local rewrite model availability still gates whether model-backed Vibes can run

### KeyVox Vibes Trial Duration Runtime Flag

Behavior:

- `KEYVOX_VIBES_TRIAL_DURATION_SECONDS` overrides the local Vibes trial duration in debug builds
- the value is parsed as a positive number of seconds
- when the user starts a trial while the flag is active, the debug duration is persisted so restarts keep evaluating the same short test window
- production builds ignore the override and use the duration from `KeyVoxVibesTrialPolicy`

### KeyVox Vibes Trial Reset Runtime Flag

Behavior:

- `KEYVOX_RESET_VIBES_TRIAL` removes only `KeyVox.App.VibesTrialStartedAt.v2` and the debug Vibes trial duration override in debug builds
- the flag does not clear purchase state, intro state, selected Vibe, or other Vibes defaults
- production builds ignore the reset flag

### KeyVox Vibes Intro Runtime Flag

Accepted truthy values:

- `1`
- `true`
- `yes`

Behavior:

- `KEYVOX_FORCE_KEYVOX_VIBES_INTRO` forces the full A/B/C KeyVox Vibes intro flow for development and design work
- the flag does not start the trial or unlock Vibes
- the forced intro still uses the normal app-owned Vibes sheet surface

### Onboarding Screen Order

Current onboarding order is:

1. welcome
2. language selection
3. model and microphone setup
4. Dictation Shortcut and Action Button guide
5. keyboard languages
6. keyboard enablement
7. keyboard tour

`OnboardingFlowView` slides each new screen in from the trailing edge over the one before it. The screens with a navigation bar (setup, the Shortcut guide, keyboard languages, and keyboard enablement) wrap their content in `OnboardingNavigationStack` rather than a plain `NavigationStack`: a sliding navigation stack works out its side safe areas from where it sits on screen at that moment, so on a display with a side safe area, such as the folded iPhone Duo's status column, its content would get narrower or wider while it moves and its text would re-wrap during the slide. `OnboardingNavigationStack` lays the content out at the width the screen settles at, measured outside the navigation stack, so the width stays the same for the whole slide.

### Language Selection Contract

- onboarding lists the Whisper Base language catalog plus Auto Detect before model download
- the selected language is persisted through both `OnboardingStore.onboardingDictationLanguage` and `AppSettingsStore.whisperDictationLanguage`
- returning from setup must restore the prior selection and checkmark rather than defaulting or re-resolving it
- when search has focus, Continue dismisses the keyboard before advancing; the language screen remains visually unchanged while the setup screen moves over it
- the short advance lock prevents repeat input but must clear when `shouldShowLanguageSelectionScreen` becomes active again

### Setup Screen Contract

The setup screen owns two prerequisites:

- model ready
- microphone permission granted

Rules:

- the combined keyboard-and-Shortcut setup handoff stays gated until the model install state is `.ready` and microphone permission is granted
- microphone permission may be completed while the model download is still running
- model download may continue while the user works through the other visible steps
- tapping the onboarding model download action must present an explicit download confirmation with the Whisper Base model name and approximate size before `ModelManager` starts the download
- when microphone access is denied, onboarding must route the user to app settings rather than pretending the permission can still be requested in place
- Continue records a pending Dictation Shortcut setup route and advances into the guided Shortcut pages
- keyboard enablement is intentionally deferred until after the Shortcut/Action Button guide

### Dictation Shortcut and Action Button Setup Contract

The same eight-page content model is reused in three presentation modes. A device with an Action Button shows all eight pages; iPad and devices with a hinge have none, as `AppActionButtonPresence` decides from `AppDevice.isPad` and `AppHingePresence.hasHinge`, so they show only Shortcut Intro and Add Shortcut, and setup ends once the shortcut is added. Each presentation reads the hinge state it observes, so a hinge the system reports after launch hides the Action Button pages from then on, and a guide showing one of them moves to Add Shortcut:

- onboarding mode is controlled with Back, Skip, and a single bottom CTA; page swiping and page-indicator navigation are not enabled
- existing-user introduction mode is freely swipeable, retains the guided CTA sequence, exposes close before the final step, and uses Finish on the final page once that page's own step is done: Action Button Demo Handoff with an Action Button, Add Shortcut after installation was requested without one
- Settings reference mode is freely swipeable with close available throughout; only Add Shortcut exposes its installation action and Action Button Shortcut Selection exposes Open Settings

Shared rules:

- `DictationShortcutSetupPage` owns page order, the pages available with and without an Action Button, the page a guide moves to when its page stops being shown, accessibility descriptions, bundled video names, native media dimensions, and optional viewport width
- all nine bundled videos live under `Resources/DictationShortcutSetup/`; `ShortcutHero.mov` supplies the centered brand animation of the Dictate Anywhere intro page, which the Speak Anywhere intro page also plays, and `ShortcutHeroGlow.mov` replaces it on an iPhone with a hinge with the glowing shortcut alone, without the phone and the arrow pointing at the Action Button; `ShortcutIntroView` switches to it when the hinge is reported, while the seven semantically named instructional assets cover Shortcut installation, Action Button setup, and both dictation demonstrations
- only the selected page may actively play; videos loop and restart through `LoopingVideoPlayer` when their page becomes active
- Add Shortcut invokes `DictationShortcutInstaller`; after the first request, the guided CTA becomes Next so returning from Shortcuts does not reopen installation automatically
- Open Settings invokes `DictationShortcutSettingsOpener`; after the first request, the guided CTA becomes Next so returning from Settings preserves progress
- onboarding Skip and the final page's Set Up Keyboard action both clear the pending Shortcut route and record the pending keyboard language step; without an Action Button, Add Shortcut becomes Set Up Keyboard after installation was requested
- returning from the keyboard language step shows the guide on the page the user left it: the final page after finishing the guide, or the page Skip was tapped on; after a relaunch the guide reopens on the final page with its step already done
- page indicator navigation moves only one page per action and exposes VoiceOver adjustable previous/next behavior
- the onboarding and browsing presentations use an inline navigation title; browsing pages span the full screen width with safe-area padding inside each page so neighboring pages never show beside the current one
- on iPad the intro page's content and the bottom action area sit in the app's readable-width column, and each video is kept no taller than its page

### Existing-User Introduction Contract

- `DictationShortcutSetupIntroController` presents the guide once to users who completed onboarding before the current launch and have not handled the guide
- automatic guide scheduling is suppressed during onboarding, return-to-host, update-prompt presentation, and competing feature sheets
- completing new-user onboarding marks the guide handled because those users already saw the same content in-flow
- opening the guide from Settings also marks the automatic introduction handled
- the Dictation Shortcut guide has automatic priority over KeyVox Vibes and KeyVox Speak introductions
- the automatic lineup is Scratch and Clips, the Dictation Shortcut guide, KeyVox Vibes, then KeyVox Speak
- `ScratchClipsIntroController` decides when the Scratch and Clips introduction shows. It works in visits: a visit runs from KeyVox becoming active until it goes to the background, and the introduction shows at most once in one. `AppRootView` hands it a `VisitContext` whenever one of its facts changes: KeyVox is active, the launch destination is resolved, onboarding is complete with the tabs showing, the update check is running (`AppUpdateCoordinator.isRefreshingPromptState`), something else is on screen or due (an update prompt, another introduction, a purchase or unlock sheet, a due Speak paste sheet, or anything that blocks the review request), and recording, transcription, or Speak is under way
- the introduction shows the moment a visit has settled, with no delay of its own: an unresolved launch or a running update check keeps the visit waiting and is asked about again when it changes; a visit with something else going on is passed over; so is one in which the person changed tabs while it waited, and one a route arrived in, which every route reports through `KeyVoxApp.handle(route:shouldPresentReturnToHost:)` before it is handled. A passed-over visit keeps the introduction for the next one
- a route arriving, or recording, transcription, or Speak starting, while the introduction shows closes it for a later visit. Only Close, or Scratch opening by any path (`AppTabRouter.isScratchPresented`), retires it for good (`ScratchClipsGuidanceStore.completeDiscovery()`); putting Clips on the toolbar does not
- while the introduction has not been retired, and for the rest of a visit it showed in, the introductions after it wait (`holdsLaterIntroductions`): both places that schedule them, `AppRootView.updateKeyVoxSpeakIntroPresentation(for:)` and the app's activation handler in `KeyVoxApp`, call `holdLaterIntroductions(...)`, which cancels their pending presentations and marks Vibes and Speak for a later eligible launch, leaving what each has already shown as it is. A due Speak paste sheet is a step someone needs, not an introduction, so it keeps its turn. The review request waits too
- `ScratchClipsIntroSheetView` is one page (`ScratchClipsIntroSceneView`) over actions that stay at the bottom; a swipe does not dismiss it. Open Scratch dismisses the sheet and then opens Scratch through `AppTabRouter.openScratch()`. Add Clips to Your Keyboard, offered only while Clips is off the keyboard toolbar, pushes a guided Toolbar screen onto the sheet's own stack (see Toolbar Screen)
- `ScratchClipsGuidanceStore` holds the only four things remembered about guiding someone through Scratch and Clips, each set once on this device and never synced: the introduction is retired, Add on the Scratch page has saved a page as a clip, the Clip saved card has shown, and Close was tapped on a Clip saved card that offered to add Clips to the keyboard toolbar. Everything else the guidance shows follows what is true at the moment

### Speak Anywhere Setup Contract

The Speak Anywhere steps set up the bundled Speak Anywhere shortcut on the Action Button. They follow the dictation shortcut guide's order and are one page model shown in three places. A device with an Action Button shows seven pages: Shortcut Intro, Add Shortcut, Action Button Intro, Action Button Settings, Action Button Shortcut Option, Action Button Shortcut Selection, and Try It. iPad and devices with a hinge have no Action Button (`AppActionButtonPresence`), so they show Shortcut Intro, Add Shortcut, and Try It; Try It works however the shortcut is started, so every device shows it. Each place reads the hinge state it observes, so a hinge the system reports after launch hides the Action Button pages from then on:

- the full Speak intro shows them after Speak's own pages (A, B, and setup)
- the faster-Speak sheet shows them after the faster page
- the Speak re-invite shows them after its setup page
- in all three sheets Try It follows Action Button Shortcut Selection with an Action Button and Add Shortcut without one, so Try It is the last page and its bottom button is the sheet's finishing action; a sheet showing an Action Button page when a hinge is reported moves on to Try It
- the Speak Anywhere row in the KeyVox Speak settings card, under the Speak Timeout the way the Dictation Shortcut row sits in the Dictation settings card, opens them alone in a full-screen cover that is freely swipeable with close available throughout; only Add Shortcut exposes its installation action and Action Button Shortcut Selection exposes Open Settings; without an Action Button, Try It follows Add Shortcut directly, and a cover showing an Action Button page when a hinge is reported moves on to Try It
- Speak help presentations (the Home info button and the keyboard's Speak setup route) never show them

Shared rules:

- `SpeakAnywhereSetupPage` owns page order, the pages available with and without an Action Button, the page a guide moves to when its page stops being shown, each video page's sentence, bundled video names, native media dimensions, and optional viewport width
- `KeyVoxSpeakSheetView.Scene.speakAnywhere` carries a page into the Speak sheet's scene list; `IntroPresentation.full`, `IntroPresentation.fasterIntroduction`, and `IntroPresentation.reinvite` build their scenes from every page, `KeyVoxSpeakFlowRules.displayedScenes` leaves out the pages the device does not show, and `KeyVoxSpeakFlowRules.finishingScene` skips the steps along with the paste page, so each sheet still finishes the way its last Speak page would
- the three Speak videos live under `Resources/SpeakAnywhereSetup/` (`SpeakAnywhereAddShortcutPage.mov`, `SpeakAnywhereActionButtonIntro.mov`, and `SpeakAnywhereActionButtonShortcutSelection.mov`) with the pixel sizes of the dictation videos they stand in for; Shortcut Intro, Action Button Settings, and Action Button Shortcut Option play the dictation guide's own files
- Shortcut Intro is `ShortcutIntroView`, the dictation guide's intro page, with `ShortcutIntroPurpose.speakAnywhere` giving it the Speak Anywhere title and its own any-app row with the Speak mark; its subtitle, Control Center and Action Button rows (both leave the Action Button out on a device without one), footnote, entrance animation, and `ShortcutHero.mov` (`ShortcutHeroGlow.mov` on an iPhone with a hinge) are the dictation page's own
- every video page is `ShortcutSetupVideoPageView`, the layout the dictation guide's video pages use, so a video sits, crops, and captions the same way in both guides; the settings cover is `ShortcutSetupPagerView`, the shell the dictation guide's browsing presentations use
- the Speak sheets page through `ShortcutSetupPagingView`, the guide's own pager, which does not clip its pages, and start a shortcut video as far down the sheet as the guide's navigation bar is tall: the sheet carries that same bar, empty and unseen, reads its height from the safe area, and lays its own content out up to the top of the sheet as if the bar were not there; a video therefore has the same top position and the same bottom edge as in the dictation guide's sheet, running behind the dots and the button to the bottom of the sheet
- only the selected page may actively play its video
- `SpeakAnywhereSetupFlowRules` decides each step's button: in the sheets Add Shortcut and Open Settings each become Next once asked for, so returning from Shortcuts or Settings does not reopen them, Shortcut Intro and Action Button Intro show Continue, and the other steps show Next, except that Try It, which ends the sheet, shows a Speak Anywhere button that carries out the sheet's finishing action; the settings cover shows a button only on Add Shortcut and Action Button Shortcut Selection
- `SpeakAnywhereSetupController` runs the two actions and remembers that each was asked for while the steps are open: Add Shortcut invokes `SpeakAnywhereShortcutInstaller`, and Open Settings invokes `DictationShortcutSettingsOpener`; a failure shows the steps' error alert
- setup never walks through adding the shortcut to Control Center, and none of its copy says the shortcut is already in Control Center; the intro page only says it can be added there, as the dictation intro page does
- presenting the settings cover, and returning to the app while it is open, defers the automatic KeyVox Vibes and KeyVox Speak introductions the way the Dictation Shortcut reference guide does

Try It page:

- shows the Speak mark, an instruction to copy the passage and try the shortcut, the passage, and a Copy Text button that reads Copied for a moment after it copies the passage through `CopyFeedbackController`
- the passage is English in every language because Speak only speaks English, and it is not in the string catalog
- `SpeakMarkView` draws the mark from two shapes: `SpeakMarkBodyShape`, the speaker, which never moves, and `SpeakMarkWaveShape`, the wave, whose height follows `waveAmplitude` (1 is the mark as drawn) while its ends and thickness stay put; the mark shares nothing with `LogoBarView`
- `SpeakMarkVoiceView` moves the mark with a voice: while the page is the one showing and Speak is audibly playing, a `TimelineView` reads `TTSManager.currentPlaybackLoudness` each frame and eases the wave's height and the mark's glow to it, starting from the mark's resting shape and easing into following the voice over its first moments with no jump; when the voice stops, by ending, pausing, or the page going away, both ease back to the mark's resting shape with no jump, and the timeline is paused so nothing is read
- `TTSPlaybackCoordinator.currentPlaybackLoudness` is worked out on request from the samples playback already keeps and the playback position it already tracks: `TTSPlaybackLoudness` takes the RMS of the 80 milliseconds ending at that position and maps it to 0 through 1. It installs no tap, schedules nothing, and changes nothing in the audio engine, so seeks, pauses, resumes, and stop fades are untouched, and it reads 0 while playback is paused, fading out, or not running
- `ShortcutSpeakCoordinator.playedRunCount` counts the runs of the Speak Anywhere action that led to Speak playing: a run passed text, as the bundled shortcut passes the clipboard, that started playing without the app, and a run handed to the app, as the Speak in KeyVox App Shortcut's run without text is, once Speak starts playing something it was not already playing when the run was handed over. When it rises while the page is the one showing, the page replaces the instruction with a "You're all set" check and plays the success haptic, so the result shows even with the volume low; a busy run, a failed run, or a run handed to the app that the app does not play is not counted
- Speak starting closes a Speak intro or help sheet that is open, except a sheet that has the Try It page, which asks for Speak to be started while it is open and stays up

### Keyboard Language Step Contract

- `OnboardingKeyboardLanguagesScreen` comes after the Shortcut guide and before keyboard enablement, so the keyboard already types in the user's languages and layouts when it is first turned on
- it shows the same keyboard language settings as the Languages settings screen through the shared `KeyboardLanguagesSettingsContent`: the Languages and Layout cards, the full-screen keyboard language list, and, while more than one language is selected, the language switch video and the warning line saying how to switch
- choices save as they are made, exactly as in Settings; Continue only moves on to keyboard enablement
- Back returns to the Shortcut guide on the page the user left it, or on its final page (Action Button Demo Handoff with an Action Button, Add Shortcut without one) with its step already done after a relaunch

### Keyboard Enablement Contract

- `OnboardingEnableKeyboardScreen` owns the explicit KeyVox keyboard and Allow Full Access instructions after the keyboard language step
- the bundled `Resources/Onboarding/EnableKeyboard.mov` animation demonstrates the system-settings steps
- opening Settings clears stale keyboard-onboarding presentation state before leaving the app
- when the app becomes active, `OnboardingKeyboardAccessProbe` refreshes enablement and arms the pending keyboard-tour route once the KeyVox keyboard is enabled
- Back returns to the keyboard language step without discarding the pending setup journey

### Download Confirmation Contract

Any user-facing model or voice download must be confirmed before the manager starts work.

Rules:

- `DownloadConfirmation.swift` owns the shared confirmation styling and the per-resource title/message copy.
- Confirmation copy must stay specific to the requested resource: Whisper Base, Parakeet TDT v3, KeyVox Vibes AI, the shared Speak engine, an individual Speak voice, or the combined first-use Speak engine plus selected voice.
- Confirmations must disclose the pinned approximate download size for that resource path.
- Home and Settings must route download requests through the `MainTabView`-owned confirmation overlay so the overlay covers tab content, the navigation toolbar, and the tab bar.
- The KeyVox Speak voices screen (`SpeakVoicesScreen`) is a full-screen cover above that overlay. It owns the download and delete overlays covering its list and bottom button.
- The shared `deletionConfirmation` card takes the presenting screen’s optional `DeletionConfirmationItem` and confirmation action. The card dismisses the keyboard on appearance. `MainTabView` owns dictation model, Vibes AI, and learned-words items. Speak Voices owns engine and voice items. The Keyboard Toolbar screen owns its reset, the full-screen Scratch cover owns its Clear confirmation, and the clip editor sheet owns its Delete confirmation, attached so that it shows above the editor.
- The KeyVox Speak and KeyVox Vibes sheets must own their own sheet-level confirmation overlays so scene content, the pinned bottom CTA section, and sheet chrome are covered while confirmation is active.
- Vibes Scene C and `KeyVoxSpeakInstallCardView` must request confirmation from their sheet instead of starting downloads directly.
- When the shared Speak engine is already ready, the KeyVox Speak install card must request the voice-only confirmation; it should request the combined engine-plus-voice confirmation only when the shared Speak engine is missing.
- Repair actions may continue to run through the existing repair paths; this confirmation contract is for user-started downloads. The exception is the KeyVox Speak voices screen, whose engine and voice repair buttons must show the same download confirmation as their download buttons before the repair starts.

### Keyboard Tour Contract

The keyboard tour resumes after the user returns from keyboard enablement in Settings.

Rules:

- it is full-screen, not a sheet
- it autofocuses a text field so the KeyVox keyboard can appear immediately
- it uses `KeyboardObserver` height to pin the input above the keyboard; that height is how much of KeyVox's window the keyboard covers, which on iPad may be less than the keyboard's height or nothing when the window ends above it
- on iPad the input keeps to the app's readable content width
- it is driven by `OnboardingKeyboardTourState` scene progression (`a` -> `b` -> `c`)
- scene A uses the bundled `Resources/Onboarding/KeyVoxKeyboardSelection.mov` animation; the removed keyboard-menu image sequence is not part of the current flow
- each scene keeps its own bottom padding, so a scene's area does not change while it slides out; scenes B and C fill the whole space between the bottom of the top bar and the top of the text box, using the text box's measured height
- scene A's video keeps its full size where that area is tall enough and shrinks to fit on shorter screens, so it never sits under the top bar
- the top bar title stays centered while it fits beside Finish; at text sizes where it would not, it centers in the room left of Finish so the two never touch
- scene B centers the animated logo in that space with "Tap the microphone & speak." above it; a hidden copy of the instruction below the logo keeps the logo centered while the instruction keeps its place
- in scene B, "Tap again to transcribe." sits inside the text box, as scene A's Globe instruction does; it stays hidden until the keyboard comes up, then fades in quickly, and leaves the moment any text lands in the box
- scene C centers the check mark and "You're all set" in that space
- the final completion action is disabled until the user has both shown the KeyVox keyboard and completed a first non-empty transcription while the tour is active
- stale old keyboard-ready state must not be enough to finish onboarding
- completing the keyboard tour clears the pending keyboard-tour handoff and completes onboarding directly
- `ReturnToHostView` remains suppressed for the rest of that launch after onboarding completion

### Keyboard Access Detection

Keyboard onboarding detection is deliberately split across three signals:

- app-side detection that the keyboard is enabled in system settings
- extension-side confirmation that the keyboard was presented
- extension-side confirmation that the keyboard launched with Full Access through the App Group bridge

`OnboardingKeyboardAccessProbe` is the app-side read surface for:

- `AppleKeyboards` enablement
- `keyboardOnboardingPresentation_timestamp`
- `keyboardOnboardingHasFullAccess`
- `keyboardOnboardingAccess_timestamp`

## Shared Storage and IPC Contract

`KeyVoxIPCBridge` is the only source of truth for app-extension and app-widget coordination.

### App Group `UserDefaults` Transport Keys

- `recordingState`
- `recordingState_timestamp`
- `latestTranscription`
- `latestTranscriptionID`
- `latestTranscriptionStyleIdentifier`
- `latestTranscriptionIsFromEarlierDictation`
- `session_timestamp`
- `sessionHasBluetoothAudioRoute`
- `appActive_timestamp`
- `recentTTSPlayback_timestamp`
- `ttsState`
- `ttsState_timestamp`
- `ttsIsPaused`
- `ttsPlaybackProgress`
- `ttsErrorMessage`
- `keyboardOnboardingPresentation_timestamp`
- `keyboardOnboardingAccess_timestamp`
- `keyboardOnboardingHasFullAccess`
- `pendingURLRoute`
- `KeyVox.StyleRewrite.LatestDictationArtifactData`
- `KeyVox.StyleRewrite.PendingRequestData`
- `KeyVox.StyleRewrite.PendingResponseData`
- `KeyVox.Clips.PendingStarredClipOrder`

`latestTranscriptionID` and `latestTranscriptionStyleIdentifier` are written together with `latestTranscription`; the ID is the utterance ID that also identifies the latest dictation artifact. The latest transcription is never cleared: it stays until a new one replaces it, so the app shows the last real dictation after one that heard no speech, failed, or was cancelled. Starting any dictation sets `latestTranscriptionIsFromEarlierDictation`, and publishing a transcription clears it; while it is set, `currentDictationTranscription()` answers nil, so the keyboard never takes an earlier dictation's transcript as the new one's result.

`KeyVox.Clips.PendingStarredClipOrder` holds the order the keyboard's Clips drawer put the starred clips and Scratch in, as their identifiers (Scratch's is `StarredClipOrder.scratchID`), until the containing app saves it: the keyboard writes it and posts `com.cueit.keyvox.starredClipOrderChanged`, and `ClipStore` takes it, removing the key, when it loads and when that notification arrives. The KeyVox Clips part of the bridge lives in `KeyVoxIPCBridge+Clips.swift`, which only the containing app, the keyboard, and the unit tests compile, since it needs `Packages/KeyVoxClips`.

### App Group Settings Keys

- `KeyVox.TriggerBinding`
- `KeyVox.AutoParagraphsEnabled`
- `KeyVox.ListFormattingEnabled`
- `KeyVox.CapsLockEnabled`
- `KeyVox.KeyboardHapticsEnabled`
- `KeyVox.LeftHandedKeyboardLayoutEnabled`
- `KeyVox.CompactKeysEnabled`
- `KeyVox.CompactKeysActive`
- `KeyVox.SplitKeyboardEnabled`
  - whether the keyboard may split on an open foldable's inner display in landscape, written by the containing app and read by the keyboard; missing means on
- `KeyVox.SplitKeyboardActive`
  - whether the keyboard is split where it may split, as the user last spread or pinched its keys, written by the keyboard; the containing app sets it back to split when the Split Keyboard setting is turned back on; missing means split
- `KeyVox.KeyboardTheme`
  - the saved keyboard theme's raw value, written by the containing app and read by the keyboard
- `KeyVox.AutoCapitalizationEnabled`
- `KeyVox.AutoCorrectionEnabled`
- `KeyVox.ShiftCapsLockEnabled`
- `KeyVox.PredictiveTextEnabled`
- `KeyVox.SwipeTypingEnabled`
- `KeyVox.EmojiKeyboardEnabled`
- `KeyVox.PeriodShortcutEnabled`
- `KeyVox.OpensOnNumberPage`
- `KeyVox.KeyboardTypingLanguages`
  - the keyboard's typing languages by identifier, in the order its space bar switches through them, written by the containing app; missing until the user saves a choice
- `KeyVox.KeyboardLetterLayouts`
  - the letter layout the user chose for each typing language, by language identifier, written by the containing app
- `KeyVox.KeyboardActiveTypingLanguage`
  - the typing language the keyboard last typed in, written by the keyboard
- `KeyVox.KeyboardTypingMemoryResetGeneration`
- `KeyVox.KeyboardTypingMemoryLanguageResetGenerations`
  - counts the user's resets of what the keyboard learned in one language, by language identifier; written by the containing app and read by the keyboard
  - counts the user's resets of what the keyboard learned from typing; written by the containing app and read by the keyboard
- `KeyVox.EmojiFrequentlyUsed`
  - the keyboard's Frequently Used emoji ranking, written by the keyboard
- `KeyVox.EmojiSkinTones`
  - the skin tone last chosen for each emoji, written by the keyboard
- `KeyVox.PreferBuiltInMicrophone`
  - written by the containing app; also read by the keyboard to pick the microphone for a dictation made in the keyboard
- `KeyVox.LiveActivitiesEnabled`
- `KeyVox.SessionDisableTiming`
- `KeyVox.SpeakTimeoutTiming`
- `KeyVox.TTSVoice`
- `KeyVox.SelectedVibe`

### App-Owned Persistent Defaults Keys

- `KeyVox.App.WeeklyWordStatsPayload`
- `KeyVox.App.WeeklyWordStatsInstallationID`
- `KeyVox.App.HasCompletedOnboarding`
- `KeyVox.App.HasCompletedOnboardingWelcome`
- `KeyVox.App.HasCompletedOnboardingLanguageSelection`
- `KeyVox.App.OnboardingDictationLanguage`
- `KeyVox.App.HasPendingKeyboardTour`
- `KeyVox.App.HasPendingDictationShortcutSetup`
- `KeyVox.App.HasSeenDictationShortcutSetup`
- `KeyVox.App.DismissedDictationModelUpdatePromptID`
- `KeyVox.App.ActiveDictationProvider`
- `KeyVox.App.WhisperDictationLanguage`
- `KeyVox.App.CachedAppStoreReleaseURL`
- `KeyVox.App.CachedAppStoreReleaseVersion`
- `KeyVox.App.CachedAppUpdateUrgency`
- `KeyVox.App.LastAppUpdateCheckTime`
- `KeyVox.App.IsTTSTranscriptExpanded`
- `KeyVox.App.SpeakReaderTextSize`
- `KeyVox.App.SpeakReaderTheme`
- `KeyVox.App.SpeakReaderFont`
- `KeyVox.App.SpeakReaderLineSpacing`
- `KeyVox.App.SpeakReaderDockVisibility`
- `KeyVox.App.IsTTSUnlocked`
- `KeyVox.App.TTSFreeSpeakUsageDayStart`
- `KeyVox.App.TTSFreeSpeakUsageCount`
- `KeyVox.App.HasSeenKeyVoxSpeakIntro`
- `KeyVox.App.HasUsedKeyVoxSpeak`
- `KeyVox.App.ShouldShowKeyVoxSpeakIntroOnNextEligibleLaunch`
- `KeyVox.App.HasSeenKeyVoxSpeakFasterIntro`
  - settled at the first launch of this version (set already for anyone who had not set up Speak with its engine installed), then set when the faster-Speak sheet, or any Speak presentation that includes the Speak Anywhere steps, is finished or dismissed
- `KeyVox.App.HasSeenKeyVoxSpeakReinvite`
  - settled at the first launch of the version that adds the Speak re-invite (set already for anyone outside `KeyVoxSpeakReinvitePolicy`'s audience), then set when the re-invite, or any Speak presentation that includes the Speak Anywhere steps, is finished or dismissed
- `KeyVox.App.IsKeyVoxSpeakPasteSetupDue`
  - set when KeyVox goes to the background after iOS first asked to paste during a Speak read; the paste sheet then appears on the next activation, and finishing or dismissing it clears this
- `KeyVox.App.HasSeenKeyVoxSpeakPasteSetup`
  - set when the one-time paste sheet is finished or dismissed, so it never appears again
- `KeyVox.App.SpeakClipboardChangeCountWhenLeft`
  - the clipboard's change count when KeyVox last went to the background, which `SpeakClipboardReader` compares when KeyVox comes back (on the activation or the first read, whichever comes first) to tell text copied in another app from text copied in KeyVox
- `KeyVox.App.SpeakClipboardChangeCountCopiedInAnotherApp`
  - the clipboard's change count when its contents last changed while KeyVox was away; a Speak read counts as text copied in another app while the clipboard still has that count, after a relaunch too
- `KeyVox.App.IsVibesUnlocked`
- `KeyVox.App.VibesTrialStartedAt.v2`
  - stores the versioned Vibes trial start date; bumping this key grants a fresh local trial without changing intro, interaction, unlock, model, or selected-Vibe state
- `KeyVox.Debug.VibesTrialDuration`
  - stores the debug Vibes trial duration used by the Vibes controller and is cleared when the debug trial is reset
- `KeyVox.App.HasSeenKeyVoxVibesIntro`
- `KeyVox.App.HasInteractedWithKeyVoxVibes`
- `KeyVox.App.ShouldShowKeyVoxVibesIntroOnNextEligibleLaunch`
- `KeyVox.App.HasCompletedScratchClipsDiscovery`
  - set when the Scratch and Clips introduction is closed on purpose or Scratch is opened
- `KeyVox.App.HasSavedScratchPageAsClip`
  - set the first time Add on the Scratch page saves the page as a clip
- `KeyVox.App.HasShownClipSavedCard`
  - set when Scratch shows the Clip saved card
- `KeyVox.App.HasClosedClipSavedSetupCard`
  - set when Close is tapped on a Clip saved card that offers to add Clips to the keyboard toolbar
- `KeyVox.App.Review.FirstLaunchAt`
  - when KeyVox first opened on this device, recorded by `AppFirstLaunchStore` and read by the review request and the Speak re-invite; the stored name comes from the review request, which recorded it first, and devices that first opened a version before it record the first launch of a version that has it
- `KeyVox.App.Review.LastSuccessfulDictationAt`
- `KeyVox.App.Review.LastRequestedVersion`

### App Group File Transport

- `live-meter-state.bin`
  - overwritten in place by the containing app through `KeyVoxLiveMeterFileWriter`, which keeps it open until the meter is cleared or the session ends and creates it again, atomically, when it has been deleted
  - read by the keyboard extension only
  - ephemeral transport, not durable storage
- `TTS/request.json`
  - staged by the containing app, keyboard extension, and share extension
  - consumed by the containing app as the single source of truth for pending copied-text playback requests
- `TTS/last-replay.json`
  - durable replay metadata containing the request, rendered sample count, and optional paused replay sample offset
- `TTS/last-replay.pcm`
  - durable replay audio payload for the last replayable copied-text playback
- `KeyVoxData.sqlite`
  - the KeyVox database (`Packages/KeyVoxSync`) holding Scratch and the clips, with its SQLite companion files and `KeyVoxData.sqlite.history-token`, the last persistent history token the app merged
  - opened by the containing app only, through its main container and, while the network is reachable, the separate iCloud container
- `Clips/starred-clips.json`
  - the starred clips in the user's order, Scratch's place among them, and Scratch's text, as `StarredClipsSnapshot` (`Packages/KeyVoxClips`) encodes them
  - written atomically by the containing app only (`ClipsKeyboardHandoff`), whenever a saved starred clip, the starred order, or Scratch's saved text changes, a change merged from another writer included, once both stores have loaded, which the app does each time it comes to the front
  - read by the keyboard extension only, which never opens the KeyVox database; a file in a format version the keyboard does not know reads as no file
- `Keyboard/typing-memory.json`
  - durable keyboard typing memory of English, the only language the keyboard typed in before it had languages (`KeyboardTypingMemoryLocation.originalFileLanguage`), in the same file and format as before, written by the keyboard extension under the current reset generation
- `Keyboard/typing-memory-<language>.json`
  - durable keyboard typing memory of every other typing language, beside the original file, in the same format
- removed by the containing app's learned-words reset: every language's after it increments `KeyVox.KeyboardTypingMemoryResetGeneration`, or one language's after it increments that language's count in `KeyVox.KeyboardTypingMemoryLanguageResetGenerations`

### Transcription AU Message Contract

`TranscriptionAUContract` is the only source of truth for the messages between the keyboard and the Transcription AU extension: the message channel name, the component description the keyboard instantiates, the commands, the outcomes, and the dictionary keys.

- `begin` starts a dictation with the keyboard's resolved Vibe, which warms up the Vibes model, and answers whether the selected dictation model is installed
- `appendAudio` adds mono Float32 audio at the sample rate sent with it, one or more capture chunks in order, and answers with the live meter after the last
- `finish` ends the audio with the keyboard's resolved Vibe at that moment, which the rewrite uses; `poll` answers `pending`, `transcript` with the text, `noSpeech`, or `failed`
- `cancel` abandons the dictation; `releaseModels` also unloads the dictation and Vibes models and drops a running restyle; before a first dictation or restyle there is nothing to free or report, and neither it nor `poll` builds anything
- `restyle` takes an encoded `KeyVoxStyleRewriteIPCRequest` and starts the rewrite; `pollRestyle` answers not accepted until it is done, then with the encoded `KeyVoxStyleRewriteIPCResponse`
- each connection the keyboard makes is its own Audio Unit in the extension, with its own dictation session and models, and every answer comes back from the call that asked, so one connection's audio, outcomes, cancels, and model release never reach another's
- an empty answer means the extension's process is gone. The keyboard treats it as a failure at once and does not keep that connection when it disconnects, so its next dictation starts the extension again

The system can keep a hosted Audio Unit alive in both processes after its host lets go of it, so `KeyboardTranscriptionAUConnectionPool` keeps the keyboard process's connections between keyboard appearances:

- a keyboard has a connection to itself from preparing until it goes away, or until its dictation finishing in the background is done; its models are then freed and the next keyboard takes the connection over
- a keyboard shown while an earlier dictation is still finishing gets another connection, which is kept the same way
- a kept connection is asked for its outcome with `poll`, which starts nothing, before it is handed out; when it does not answer in time a new one replaces it, which starts the extension again. Only one kept connection is asked each time, so a stopped extension holds up a new connection for one check at most

The extension publishes a finished dictation with `KeyVoxIPCBridge.setTranscription`, with its utterance ID and style identifier, so the keyboard inserts it and records its latest-insertion session exactly as it does for an app transcript. The extension does not write the shared recording state or the heartbeat and posts no Darwin notifications; those describe the containing app's session.

### Speak AU Message Contract

`SpeakAUContract` is the only source of truth for the messages between the containing app and the Speak AU extension: the message channel name, the component description the app instantiates, the commands, the preparation states, the failures, the dictionary keys, and the long-poll wait. `SpeakAUFrameCoding` is the only encoding of a synthesized frame on that channel, its `KeyVoxTTSChunkCompute` included; decoded frames report foreground compute, since the extension synthesizes the same way in the background.

- `prepare` and `synthesize` carry the installed Speak engine's folder, which the app resolves for both processes
- `prepare` loads the models, and with a voice also loads the voice and warms them up; it answers `preparing`, `ready`, or `failed` once the state changes or the long poll ends, and the app asks again while it answers `preparing`
- `synthesize` starts a request's text with its voice and the chunk to start from, replacing any request still running, and answers whether it started
- `poll` answers with the request's frames made since the last poll, waiting up to the long poll for the first one, and whether the request is done, with its failure; the poll that reports the request done lets the extension let go of it
- `cancel` stops a request; `unload` frees the models and drops any request and preparation
- failures are `notInstalled`, `engineFailed` with the engine's own description, `cancelled`, and `requestNotRunning`, as after an unload
- an empty answer means the extension's process is gone, which the app treats as the extension being unavailable

The extension writes no shared state and posts no Darwin notifications; the app plays its frames through the same playback path as the in-process runtime's.

## App Update Contract

The containing app owns update policy. The keyboard only consumes the shared forced-update result.

Current rules:

- `AppUpdateService` fetches the latest public version from the App Store lookup endpoint and fetches the minimum supported version from the public `iOS/app-update-policy.json` manifest in the repository
- the App Store is the only source of truth for the latest release version
- the policy manifest is only allowed to decide the minimum supported version; it must not duplicate latest-version state
- `AppUpdatePolicyEvaluator` maps:
  - current version >= latest App Store version -> no prompt
  - current version < latest App Store version and current version >= minimum supported version -> optional update
  - current version < minimum supported version -> forced update
- `AppUpdateCoordinator` caches the last resolved decision in app-owned defaults so optional updates can reappear on cold launch without requiring a fresh network fetch every time
- optional updates are dismissible only for the current process lifetime and should reappear on the next cold launch while the cached decision remains valid
- forced updates are never dismissible
- update state is not mirrored into `KeyVoxIPCBridge`; a required update keeps the containing app's permanent prompt, while the keyboard toolbar and keyboard dictation stay available
- the containing app may present update UI only on the true `.main` route
- the keyboard must not evaluate App Store or policy-manifest state directly

### Darwin Notification Names

- `com.cueit.keyvox.startRecording`
- `com.cueit.keyvox.stopRecording`
- `com.cueit.keyvox.cancelRecording`
- `com.cueit.keyvox.disableSession`
- `com.cueit.keyvox.recordingStarted`
- `com.cueit.keyvox.recordingStartFailed`
- `com.cueit.keyvox.transcribingStarted`
- `com.cueit.keyvox.transcriptionReady`
- `com.cueit.keyvox.noSpeech`
- `com.cueit.keyvox.startTTS`
- `com.cueit.keyvox.stopTTS`
- `com.cueit.keyvox.pauseTTS`
- `com.cueit.keyvox.resumeTTS`
- `com.cueit.keyvox.ttsPreparing`
- `com.cueit.keyvox.ttsPlaying`
- `com.cueit.keyvox.ttsPaused`
- `com.cueit.keyvox.ttsResumed`
- `com.cueit.keyvox.ttsFinished`
- `com.cueit.keyvox.ttsStopped`
- `com.cueit.keyvox.ttsFailed`
- `com.cueit.keyvox.pendingURLRouteReady`
- `com.cueit.keyvox.vibeSelectionChanged`
- `com.cueit.keyvox.listFormattingChanged`
- `com.cueit.keyvox.autoParagraphsChanged`
- `com.cueit.keyvox.autoCapitalizationChanged`
- `com.cueit.keyvox.autoCorrectionChanged`
- `com.cueit.keyvox.styleRewriteRequested`
- `com.cueit.keyvox.starredClipOrderChanged`

### Shared Recording States

- `idle`
- `waitingForApp`
- `recording`
- `startFailed`
- `transcribing`

### Shared TTS States

- `idle`
- `preparing`
- `generating`
- `playing`
- `finished`
- `error`

## Shared Container Layout

The App Group container is the stable cross-process boundary:

- `Models/whisper/ggml-base.bin`
- `Models/whisper/ggml-base-encoder.mlmodelc/`
- `Models/whisper/ggml-base-encoder.mlmodelc.zip` during install only
- `Models/whisper/install-manifest.json`
- `Models/parakeet/config.json`
- `Models/parakeet/parakeet_vocab.json`
- `Models/parakeet/Encoder.mlmodelc/`
- `Models/parakeet/Decoder.mlmodelc/`
- `Models/parakeet/JointDecision.mlmodelc/`
- `Models/parakeet/install-manifest.json`
- `Models/tts/pockettts/Model/`
- `Models/tts/pockettts/Voices/<voice>/audio_prompt.bin`
- `Models/.staging/whisper-base/` during staged Whisper download only
- `Models/.staging/parakeet-tdt-v3/` during staged Parakeet download only
- `Models/model-download-job.json`
- `InterruptedCapture/pending-interrupted-capture.plist`
- `InterruptedCapture/pending-interrupted-capture.audio/<id>.pcm`
- `KeyVoxCore/` for dictionary persistence
- `TTS/request.json`
- `TTS/last-replay.json`
- `TTS/last-replay.pcm`
- `Clips/starred-clips.json` for the starred clips and Scratch the keyboard's Clips drawer shows
- `Keyboard/typing-memory.json` and `Keyboard/typing-memory-<language>.json` for the keyboard's typing memory, one file per typing language
- `live-meter-state.bin` for transient keyboard indicator transport

If the App Group container is unavailable:

- dictionary persistence falls back to `Application Support/KeyVoxFallback/`
- model installation does **not** fall back and must fail loudly

## Warm Session and App Launch Contract

Warmth is controlled by `session_timestamp`.

Rules:

- `KeyVoxIPCBridge.heartbeatFreshnessWindow` is `5` seconds
- `KeyVoxIPCBridge.recentTTSWarmStartWindow` is `8` seconds
- the recorder or keyboard bridge refreshes the heartbeat while the app is active enough to be considered warm
- `KeyboardWarmStartPolicy` decides when the keyboard bridge may advertise warmth: the app is active, a dictation session is active, a dictation is still recording, processing, or transcribing, TTS is active, or Live Activities are turned off
- a backgrounded, idle app with no active session and Live Activities on withdraws the heartbeat, because iOS refuses to start a Live Activity from the background; the keyboard then takes the cold path so the app is foreground when the session's Live Activity starts
- recorder-tap heartbeats are not gated, because they only run while monitoring is active
- the extension treats the app as warm only when the heartbeat is newer than that window
- the keyboard may use a longer warm grace period when the shared state reports a Bluetooth route or recent TTS playback
- the app writes `appActive_timestamp` as its scene becomes active, refreshes it every second with the keyboard bridge's heartbeat timer while it is set, and removes it as it becomes inactive or goes to the background; the keyboard treats the app as in front only while it is newer than `heartbeatFreshnessWindow`, so one left behind by an app that stopped running without leaving the front goes stale

App in front, taken whenever `appActive_timestamp` is fresh, as when the tap is made in one of the app's own text fields:

1. keyboard shows `waitingForApp`, with the waiting timeout running
2. keyboard posts `startRecording` when the app is warm, and opens `keyvoxios://record/start` otherwise
3. keyboard shows `.recording` only once the app reports the recording started, because the app may still have to switch its microphone on; no grace period runs and the keyboard never records the dictation itself
4. an app-reported start failure or the waiting timeout shows the start-failure state

Warm path:

1. keyboard writes `waitingForApp`
2. keyboard posts `startRecording`
3. keyboard waits briefly for `.recording`
4. if the app does not take ownership in that time, as when it was closed less than the freshness window before the tap and its heartbeat has not yet gone stale, the keyboard posts `cancelRecording`, which resets the shared state to idle, and records the dictation itself on the cold path below when it has Full Access; without Full Access it falls back to URL launch

Cold path in the keyboard, taken when the app is not warm, is not in front, and the keyboard has Full Access:

1. when the keyboard appears with Full Access, `KeyboardDictationController` has `KeyboardStandaloneDictation` prepare: the capture page loads and the Transcription AU extension is connected, on the connection kept from an earlier appearance when there is one, so the first tap waits only for the microphone; the page asks for the microphone only when a capture starts
2. on a tap, keyboard shows `startingDictation` and starts `KeyboardStandaloneDictation`: the microphone capture starts and the Transcription AU extension, connected if preparing has not already done so, is sent `begin`
3. while `startingDictation` shows, the mic button shows a spinner in place of the microphone and is disabled, further mic taps are ignored, Speak is disabled, and no cancel button shows
4. once both are ready the spinner fades into the recording indicator
5. captured audio goes to the extension as it arrives, and each answer carries the live meter for the indicator
6. on stop the extension runs stop-time processing and the dictation pipeline and publishes the transcript record; the keyboard inserts it through the same path as an app transcript
7. no app switch and no Live Activity happen on this path, and the shared recording state stays untouched; `KeyboardDictationController` ignores shared-state sync while such a dictation is active
8. cancel abandons the dictation in the extension, also while it is being transcribed: the cancel does not wait for the transcript, nothing is published, and the next dictation starts without waiting for it; the extension host leaving the front cancels a dictation that is still starting and finishes one that is recording or being transcribed in the background (see Rescued Dictation below), so its transcript is never inserted into a host that is not in front
9. a call or another app's audio cutting the recording off ends it there, and what was said before then is transcribed and inserted, as the app does for a recording it has cut off; the next dictation starts a new capture
10. dismissing the keyboard cancels a dictation that is still starting, finishes one that is recording or being transcribed in the background (see Rescued Dictation below), and has the extension unload that keyboard's dictation models, once that transcript arrives; another keyboard's dictation has its own connection and models

Rescued dictation, for a keyboard dictation cut off while recording or being transcribed: by its host app leaving the front, such as a swipe to the app switcher or the host app being closed, or by the keyboard being dismissed:

- the recording stops there and `KeyboardStandaloneDictation` has the extension transcribe what was captured instead of cancelling it, without waiting for the capture page to report that it stopped; the dictation keeps itself alive past its keyboard view controller until the transcript arrives
- the extension publishes the transcript as the latest transcription, as for any dictation, and the keyboard keeps it in `KeyboardRescuedDictationStore`, in its own defaults, with the published dictation's artifact ID and style, so a later dictation replacing the latest transcription does not change what the rescued one inserts or what the dictation controls act on
- the next time the keyboard appears, or as soon as the transcript arrives while it is up, the suggestion bar shows it as one suggestion across the whole bar, truncated at the end, in place of the dictation toolbar on any page that shows the toolbar (letters, numbers, or symbols, Compact Keys included), whether or not the field holds text; off the full keyboard's letter page the bar shows only the rescued dictation, never predictions, and the number pad, which has no toolbar, does not show it
- tapping it inserts it through the same path as a dictation transcript, recorded with its own artifact ID and style; once it has been on screen, typing, deleting, or choosing an emoji stops offering it, and so does dismissing the keyboard; a rescued dictation that has not been on screen yet, such as while the number pad shows, stays kept; the mic and the other controls leave it offered
- nothing is inserted without the tap, and no notification is posted

A recording that cannot start because the audio is busy shows the start-failure state, the same as one the containing app could not start, with no app switch: the microphone being handed over muted because a call holds it, a call or another app's audio cutting the capture off before it started, or the dictation not starting within the waiting timeout.

Any other failure on that path falls back to the cold path through the app, never silently, so the app's own recording start decides the outcome and shows the start-failure state itself when it cannot record: the microphone capture being refused or failing to start, the capture page failing to load, the microphone capture failing or its web content process ending, the extension not being found, not instantiating, or its process ending, `begin` refused because the selected model is missing, or the pipeline failing. Without Full Access, and when the mic is tapped while copied text is being spoken, the keyboard takes the cold path through the app directly.

Cold path through the app:

1. keyboard launches `keyvoxios://record/start`
2. `AppSceneDelegate` captures the scene connection URL before the first root render
3. `AppRootView` holds on a neutral background until launch routing resolves
4. the app presents `ReturnToHostView`
5. the user returns to the host app once the session is active

`ReturnToHostView` must never interrupt onboarding.

A dictation made in the keyboard is recorded while the app is not running or is suspended, so on activation the app adopts the shared latest transcription and the persisted weekly word stats instead of trusting what it held in memory.

## Background Dictation Shortcut Contract

The Toggle Dictation App Shortcut is another controller for the existing shared dictation session. It does not own a recorder, transcription provider, or parallel session state.

The signed workflow can run from Shortcuts and can be assigned by the user to system surfaces such as the Action Button or Control Center. KeyVox owns the intent, workflow, installer, and guidance; iOS owns those system assignments.

### Intent and Coordination

- `ToggleKeyVoxDictationIntent` conforms to `AudioRecordingIntent` and `LiveActivityIntent`, uses `openAppWhenRun = false`, and supports background execution on system releases that expose background intent modes.
- `ShortcutDictationCoordinator` reads the state owned by `TranscriptionManager`: idle starts recording, recording stops it, and capture processing or transcription returns busy.
- Shortcut recording starts with `isFromURL = false`; it must not present the keyboard cold-launch `ReturnToHostView` flow.
- `TranscriptionStartCommandResult` and `TranscriptionStopCommandResult` are the typed boundary between the coordinator and transcription owner.
- Live Activity preparation must complete before background microphone startup. Disabled Live Activities or failed preparation prevent recording from starting, and failed recorder startup releases the pending activity state.
- Once recording starts from the intent, the Live Activity it required stays showing until the dictation session ends, even if the user turns Live Activities off mid-session.

### Result Delivery

- Starting a recording returns no shortcut value.
- Stopping with no speech returns no shortcut value.
- A completed stop returns the final processed transcript.
- Busy and operational failures become App Intent errors rather than text output.
- The signed workflow checks whether the intent returned a value before running completion actions; completed text is copied to the clipboard, included in the notification, and followed by completion vibration.
- If the KeyVox keyboard is visible, it observes the same `transcribingStarted` and `transcriptionReady` IPC events and inserts the current result through the existing keyboard composition pipeline. Starting any new recording marks the previously published IPC transcript as an earlier dictation's, so reconciliation cannot insert an older result while the app still shows it as the latest transcription.

### Optional Immediate Microphone Release

`Release Mic Immediately` is an App Intent parameter and defaults to `false`.

- Off preserves normal warm-session behavior while a Live Activity is showing and lets the configured session timing decide when monitoring ends.
- On attempts to stop monitoring immediately after audio capture, while transcription continues from the captured frames.
- A failed first release attempt must never discard or replace the user's transcription.
- After transcription finishes, `TranscriptionManager` retries the immediate release once.
- If the retry also fails, the session stays active and the configured idle timeout is re-armed for later cleanup.
- Because the system requires a Live Activity whenever this intent leaves the microphone active, a stop requests immediate release whenever no Live Activity is actually showing, even with the parameter off. Dismissed or ended activities do not count as showing.

### Shared-State Reconciliation

- The keyboard may temporarily observe a cold heartbeat immediately after microphone release even though transcription is still active.
- A recording or transcribing state whose timestamp remains inside `heartbeatFreshnessWindow` must be preserved during that gap.
- A cold recording or transcribing state with an expired or missing timestamp is stale and must be cleared.
- The heartbeat write throttle resets when session activity is cleared so the next legitimate heartbeat can recreate shared warmth immediately.

### Installation Ownership

- `iOS/Shortcuts/Toggle KeyVox Dictation.wflow` is the editable workflow source.
- `KeyVox iOS/Resources/Shortcuts/Toggle KeyVox Dictation.shortcut` is the signed distributable bundled with the app.
- `iOS/Shortcuts/Speak Anywhere.wflow` is the editable source of the Speak Anywhere shortcut: one Speak Anywhere action whose `Text` input is the clipboard. Shortcuts reads the clipboard for it, which the app cannot do from the background.
- `KeyVox iOS/Resources/Shortcuts/Speak Anywhere.shortcut` is its signed distributable bundled with the app.
- The Dictation Shortcut row on the Dictation settings screen opens the reusable reference guide rather than installing immediately.
- Add Shortcut is the app-owned installation entry point in onboarding, the existing-user introduction, and Settings reference modes.
- `BundledShortcutInstaller` opens a bundled shortcut directly where supported and otherwise presents the standard system share sheet, which exposes Shortcuts and Save to Files. `DictationShortcutInstaller` and `SpeakAnywhereShortcutInstaller` each name their shortcut and word its errors.
- The Speak Anywhere row in the KeyVox Speak settings card opens the Speak Anywhere steps, whose Add Shortcut installs the bundled Speak Anywhere shortcut (see Speak Anywhere Setup Contract).
- Open Settings on Action Button Shortcut Selection uses `DictationShortcutSettingsOpener` to open system Settings while the guide explains the Action Button selection steps.
- Installation or Settings-opening failures remain guide presentation errors; they do not alter dictation session state.

## Session Lifecycle and Safety Policy

`TranscriptionManager` owns session policy through `SessionPolicy`.

### Public Session State

- `idle`
- `recording`
- `processingCapture`
- `transcribing`

### Default Policy

- idle timeout: `900` seconds, taken from `SessionDisableTiming.default` (15 minutes), which is also the dictation timeout setting's default when none is saved; a timeout the user already picked is kept
- no-speech abandonment timeout: `45` seconds
- post-speech inactivity timeout: `180` seconds
- emergency utterance cap: `900` seconds

### Session Rules

- monitoring mode and active dictation are separate concepts
- enabling a session warms the recorder without starting an utterance
- disabling a session while idle tears down immediately
- disabling a session during an utterance defers shutdown until the current work finishes
- the Dictation settings screen reads and configures session timing, but `TranscriptionManager` remains the runtime owner
- session timing may disable monitoring immediately, after the configured idle timeout, or never; changing from `Never` to a timed preset must re-arm an idle timeout when an active idle session is currently monitored/idle
- KeyVox Vibes warmth hooks are tied to an utterance lifecycle, not the whole session lifecycle; a user may keep monitoring alive indefinitely, so prewarm/release calls must stay utterance-scoped and must not become session-level model retention policy

### Safety Rules

- likely silence short-circuits to `noSpeech`
- long no-speech or post-speech inactivity cancels the utterance
- the emergency utterance cap cancels runaway recordings
- cancellation keeps the session alive unless a deferred shutdown was already pending

## Audio Capture Contract

`AudioRecorder` owns iOS-specific audio behavior.

- audio session category: `.playAndRecord`
- audio session options: `.defaultToSpeaker`, `.mixWithOthers`, `.allowBluetoothHFP`
- active session sample rate: keep the hardware route's native sample rate
- downstream recorder output format: mono float PCM, non-interleaved, `16000` Hz

Recorder file split:

- `AudioRecorder+Session.swift` owns session setup, engine lifecycle, route recovery, and interruption observation
- `AudioRecorder+Streaming.swift` owns buffer conversion, accumulation, and live metering
- `AudioRecorder+StopPipeline.swift` owns stop-time and interruption-time capture finalization
- `StoppedCaptureProcessor.swift` owns the stop-time processing itself, including silence rejection, for the recorder and the Transcription AU extension
- `AudioCaptureTuning.swift` owns the capture output format, signal thresholds, and normalization values for the recorder, the keyboard, and the Transcription AU extension
- `CaptureAudioConverter.swift` owns converting capture chunks to that format, for the recorder, the keyboard, and the Transcription AU extension

Bluetooth routing rule:

- the recorder baseline stays on the historical HFP-capable warm-session contract
- preserved TTS playback does not share that exact category-option set
- this inconsistency is intentional: moving the recorder baseline onto the preserved-TTS route-family policy caused Bluetooth `newDeviceAvailable` interruptions to tear down the warm session before TTS began
- `AudioBluetoothRoutePolicy` is therefore scoped only to preserved TTS playback, where it maps:
  - built-in microphone preferred -> `.allowBluetoothA2DP`
  - built-in microphone disabled -> `.allowBluetoothHFP`
- do not merge the recorder baseline and preserved-TTS policy owners unless logs prove the recorder warm session survives the route-family change

Engine lifetime rules:

- monitoring mode can keep the engine warm after a completed dictation
- stopping a single utterance does not necessarily shut down monitoring
- full shutdown happens only through explicit session teardown or external process loss

### Live Metering

The recorder publishes:

- `audioLevel`
- `LiveInputSignalState`
- `maxActiveSignalRunDuration`
- whether meaningful speech has been observed during the current capture

`audioLevel` and `LiveInputSignalState` follow speech presence, not loudness alone. `AudioCaptureAccumulator` feeds each converted 16 kHz chunk to a `LiveVoiceActivityDetector` from `KeyVoxVoiceActivity`, loaded the first time a recording start resets the capture state and reset with every capture. Creating the live detector limits whisper.cpp's console output to warnings and errors for the whole process, because each window's detection pass logs informational lines. The loudness level is scaled by the latest speech probability, and the signal state becomes active only when the audio is loud enough and that probability reaches `VoiceActivityConfiguration.standard.threshold`. If the detector cannot load, the meter follows loudness alone. `maxActiveSignalRunDuration` and meaningful-speech tracking stay loudness based.

The keyboard never samples the recorder directly. It only consumes `live-meter-state.bin` through `KeyboardIPCManager` and `AudioIndicatorDriver`.

For a dictation made in the keyboard, the Transcription AU extension computes the same meter with `AudioCaptureAccumulator` and returns it in its answer to each audio chunk; `KeyboardStandaloneDictation` hands the latest one to `AudioIndicatorDriver`.

### Stop-Time Processing

When recording stops:

1. raw frames are collected
2. internal gaps are removed
3. silence classification runs
4. true silence and likely silence clear `outputFrames`
5. accepted captures become `StoppedCapture.outputFrames`

Interrupted captures follow the same post-stop processing rules before they are staged for recovery.

### Keyboard Microphone Capture

A keyboard extension cannot open the microphone itself, but a web view in its view tree can. `KeyboardMicrophoneCapture` owns that web view and `MicrophoneCapture.html`, the page that records.

- the page is served from the keyboard's bundle through `KeyboardMicrophoneCaptureSchemeHandler`'s custom scheme
- the web view is one point square, nearly transparent, and takes no touches; it is created and its page loaded when the keyboard appears with Full Access, and it stays mounted until the keyboard's view controller is released or its presentation is (`releasePresentation()`), registered with `KeyboardPresentationViewRegistry`; the system can build a new keyboard view controller each time the keyboard comes up, and each builds its own
- capture needs Full Access, the keyboard's `NSMicrophoneUsageDescription`, and the containing app's microphone permission; the web view's permission request is granted for the microphone only
- the page sends mono Float32 audio at the microphone's sample rate, and `KeyboardStandaloneDictation` converts each chunk to the recorder's output format with `CaptureAudioConverter`, the converter the recorder's accumulator uses, so audio waiting for the extension is small and the extension's accumulator passes it through unchanged
- audio waiting while the extension is slow to answer goes in messages of about a second, in order, since a message exists several times over while it is sent; a cancel drops audio still waiting, and `finish` follows all of it
- the page asks for the microphone the containing app's Prefer Built-In Microphone setting picks: with it on, `KeyboardMicrophoneSelection` passes the built-in microphone's WebKit ID, and the page requires that device; with it off, or before the keyboard has that ID, WebKit picks the microphone
- a page sees its microphones' names and IDs only once it has recorded, and the keyboard builds a fresh page each time it appears, so after each capture the page lists its microphones and `KeyboardMicrophoneSelection` keeps the ID of the one named like the built-in microphone, in the keyboard's own defaults
- the ID is required rather than preferred because WebKit does not always honor it as a preference
- an ID that is not listed when the capture starts is rejected by WebKit as overconstrained, and the page asks again without one, so WebKit picks the microphone
- the page requests `echoCancellation: true`; without it the web view's audio level falls under the silence thresholds, so speech is rejected as silence
- a failed page load, a failed capture, an ended microphone track, or the web content process ending reports a failure, and the next dictation loads the page again
- a call ringing or in progress hands the microphone over muted, and the page reports that as busy; any other capture that cannot start is reported as a failure
- another app holding the audio does not stop a capture from starting; recording takes the audio over
- a call or another app's audio arriving during a capture mutes the microphone track and interrupts the audio context; the page ends the capture and reports it as interrupted instead of waiting, because a muted capture does not recover

### Shared Voice-Activity Contract

Accepted recorder output passes through the shared `KeyVoxVoiceActivity` analyzer inside each provider service:

- `KeyVoxVoiceActivity.VoiceActivityDetector` owns the actor-isolated `whisper.cpp` VAD context and loads the package-bundled `ggml-silero-v5.1.2.bin` model.
- `WhisperService+ModelLifecycle` loads the VAD detector and then the Whisper model in one background warmup, off the main actor, and releases both when the Whisper model is unloaded. Warmup loading must not run on the main actor; a transcription that starts before loading finishes reuses the in-flight warmup and waits for it inside the transcription task.
- `SpeechModelLoadQueue` runs VAD detector and Whisper model loads one at a time; the detector load stays ahead of the model load because the detector initializes the shared `whisper.cpp` runtime first.
- `WhisperService+TranscriptionCore` rejects a capture with no speech, then uses `WhisperSpeechRangePlanner` to skip chunks without speech overlap and compact padded speech ranges before decoding.
- `ParakeetService` loads its analyzer in the background through the same load queue, waits for it inside the transcription task, ends a request that was cancelled while it loaded, rejects a whole capture with no speech, and otherwise preserves the original chunk audio for Parakeet decoding.
- Both providers pass the detected speech segments into `AudioParagraphChunker`, which prefers fallback chunk boundaries inside VAD-confirmed gaps so long dictations are not split during active speech.
- If detector creation or analysis fails, each provider continues through its existing decoder and provider-specific no-speech safeguards.
- iOS targets do not copy the Silero resource or implement a second target-local VAD policy.

## Interrupted Capture Recovery

Interrupted capture recovery is now a first-class iOS runtime feature.

`TranscriptionManager+InterruptedCaptureRecovery` owns:

- staging accepted interrupted captures
- persisting recovery payloads
- delivering the partial transcript to the keyboard right after an audio interruption
- resuming recovery on app activation
- marking failed recovery attempts

`InterruptedCaptureRecoveryStore` owns the files:

- a small record holds the status and names its audio file; `InterruptedCaptureAudioFiles` keeps the audio as raw samples, written once under a new ID
- the audio is written before the record, each atomically, and the record is removed before the audio, so a record on disk never names another recording's audio
- a recovery counts as present only when its audio file has the length the record states; presence and status are read without reading the audio
- audio no record names is removed at launch and after the next save; a record that exists but cannot be read keeps its audio
- `InterruptedCaptureLegacyFile` reads the earlier single-file format, and the store rewrites it in the current one on first read

Rules:

- only captures with non-empty `outputFrames` are staged
- when an audio session interruption or stopped engine cuts off an active recording, `deliverRecorderInterruptedCapture` stages the capture and immediately runs recovery with keyboard delivery
- keyboard delivery publishes transcribing, then publishes the transcript with its recovery ID and style identifier the same way a normal stop does, so a keyboard still waiting on that dictation inserts the partial text; no speech or an empty result publishes no speech
- keyboard delivery records the pipeline result as the latest KeyVox Vibes artifact; app-activation recovery does not publish to the keyboard
- the staged capture stays on disk until recovery succeeds, so a delivery that does not finish or the user cancels is retried on the next app activation
- recovery requires model readiness; without it the capture stays pending for app-activation recovery
- recovery runs through the shared `DictationPipeline`
- successful recovery updates `latestTranscription`
- failed recovery stays visible to the app instead of being silently discarded

## Model Installation, Background Downloads, and Recovery

`ModelManager` is the source of truth for install lifecycle.

`KeyVoxModels.WhisperBaseModelArtifact` is the shared source of truth for the Whisper Base weights revision, filename, download URL, and checksum. `ModelManager` and `DictationModelCatalog` remain responsible for iOS installation layout, acceleration artifacts, readiness, and lifecycle. `ModelFileIntegrity` supplies streaming SHA-256 verification without owning those decisions.

The current iOS app treats models as rooted installs keyed by `DictationModelID`:

- `.whisperBase` installs into `Models/whisper`
- `.parakeetTdtV3` installs into `Models/parakeet`

The active provider is persisted locally through `AppSettingsStore.ActiveDictationProvider`.
It is intentionally app-local and is not synchronized through iCloud.

### Dictation Language Selection

- `DictationLanguage`, `DictationLanguageDisplayNameFormatter`, and `WhisperBaseLanguageCatalog` in `KeyVoxCore` are the shared source of truth for stable identifiers, localized display names, and the languages exposed for Whisper Base. Platform apps must not maintain duplicate language lists.
- `KeyVoxWhisper.WhisperLanguage` owns the iterable identifiers accepted by the pinned Whisper runtime. `WhisperBaseLanguageCatalog` derives the app-facing subset from that package metadata.
- `AppSettingsStore.whisperDictationLanguage` is a device-local UserDefaults preference. It defaults to Auto Detect, survives ordinary launches, and is intentionally excluded from iCloud sync so each device can use a different language.
- Missing or unsupported persisted identifiers resolve to Auto Detect. Settings controls must validate selections against `WhisperBaseLanguageCatalog` before persistence.
- `WhisperService` applies the configured language during model setup and again before each transcription request so an already-loaded model observes later setting changes.
- Parakeet TDT v3 remains automatic-detection-only. Its settings row stays visible, reports Auto Detect, provides FAQ guidance for supported languages, and does not offer a forced-language list.
- Switching providers does not discard the saved Whisper selection; returning to Whisper restores that device's previous choice.

### Install Flow

1. resolve App Group install and staging paths for the target `DictationModelID`
2. ensure directories and free space are available
3. start or resume the persisted background download job for that model’s artifact set
4. validate staged artifacts against the descriptor’s expected hashes
5. move staged downloads into the rooted final install location
6. run model-specific post-install work
7. write `install-manifest.json`
8. revalidate the final rooted install
9. warm or preload the installed model before reporting it ready

Current model-specific post-install work:

- Whisper extracts `ggml-base-encoder.mlmodelc.zip`, removes the zip, and awaits `WhisperService.preloadIfNeeded()` so the install finishes with the model loaded
- Parakeet preloads the installed Core ML directory set through `ParakeetService`

### Readiness Contract

An install is only `ready` when all of the following are true:

- the rooted install directory for that `DictationModelID` exists
- `install-manifest.json` exists and uses a supported manifest version
- manifest hashes match the expected descriptor artifact versions
- all retained installed artifacts for that model exist

Additional Whisper-specific readiness requirements:

- `ggml-base.bin` exists
- the GGML file meets the minimum size threshold
- `ggml-base-encoder.mlmodelc/` exists and is structurally non-empty
- `ggml-base-encoder.mlmodelc.zip` has been removed

Additional Parakeet-specific readiness requirements:

- the manifest-backed rooted Core ML artifact set is present under `Models/parakeet`

Partial installs are never treated as ready.

### Update and Keyboard Repair Presentation

- `PendingModelUpdatePrompt` and the `modelUpdatePrompt` view modifier own presentation of the Parakeet artifact-update choice only; callers own whether an update is pending and route Download into `ModelManager`.
- `KeyboardDictationModelStatus` performs a lightweight App Group artifact check for the active provider so the extension can distinguish not installed from action required.
- the keyboard check is warning policy, not authoritative install validation: `ModelManager` remains the owner of manifest validation, downloads, deletion, and repair.

## Copied Text Playback and PocketTTS Contract

The copied-text playback stack is app-owned even when initiated from the keyboard.

The local synthesis runtime itself lives in the separate `Packages/KeyVoxTTS` package.
That package owns:

- the PocketTTS runtime actor
- runtime asset loading, and warming up the models and a voice
- compute-mode ownership
- text normalization
- sentence and chunk planning
- SentencePiece tokenizer parsing and tokenization
- Core ML inference helpers
- streamed `KeyVoxTTSAudioFrame` emission, each frame carrying its chunk's `KeyVoxTTSChunkCompute`

Copied-text synthesis runs in the Speak AU extension, which keeps its speed while the app is in the background, and falls back to the app's own PocketTTS runtime; playback stays in the app either way.

Primary owners:

- `PocketTTSModelManager` owns shared PocketTTS Core ML runtime install state plus per-voice install state.
- `KeyVoxTTS.PocketTTSModelSource` is the shared source of truth for the PocketTTS repository and revision, the engine and voice encoder files with their SHA-256 values and sizes, the voice prompt frame format and the longest voice prompt the engine accepts, and download URLs; `Tools/KeyVoxVoiceCreation` makes new voices from the same list.
- `KeyVoxTTS.KeyVoxVoiceSource` is the shared source of truth for the voices KeyVox makes itself: the `keyvox/speak-voices` repository and revision, the voice prompt directory, and download URLs; each of those voices is published there with the recording it was made from.
- `PocketTTSModelCatalog` owns the iOS install layout of those files, which source each voice comes from, each voice prompt's SHA-256 value and size, and the repository each install records. Each voice's prompt size is also the download size the app shows for that voice.
- `PocketTTSEngine` owns PocketTTS runtime access through `PocketTTSEngineRuntime`, app-side runtime injection, explicit preparation/unload, the prewarm outside the app, prepared-runtime compute-mode guards, debug load/unload visibility, and streaming synthesis.
- `FallbackPocketTTSEngineRuntime` owns the choice between synthesis in the Speak AU extension and in the app's own runtime, and the resume of a request cut off partway.
- `SpeakAUPocketTTSRuntime` and `SpeakAUClient`, the app's `SpeakAUConnection`, own hosting the Speak AU extension and exchanging `SpeakAUContract` messages with it.
- `TTSPurchaseController` owns the one-time copied-text playback unlock, cached entitlement state, the two-free-speaks-per-day local usage policy, and the placeholder unlock-sheet presentation state.
- `TTSPlaybackCoordinator` owns audio-engine playback, deterministic runway gating, background-safe continuation, replayable-audio capture, replay seeking, and pause/resume.
- `AudioBluetoothRoutePolicy` owns the preserved-TTS Bluetooth route-family decision and is the only owner allowed to translate the built-in microphone preference into A2DP-vs-HFP playback behavior.
- `TTSManager` owns request lifecycle, playback-preparation progress, home-card replay state, replay cache persistence, paused replay restoration, system playback coordination / metadata assembly, remote transport command routing, App Group TTS state publishing, and the free-speak consumption point once a new generation has actually started.
- `TTSManager` is responsible for applying the user-facing Speak Timeout setting to PocketTTS runtime lifetime once live generation is no longer needed: immediate unload for the `Immediately` preset, delayed unload after the selected warm-retention window, or indefinite retention for `Never` after playback or a prewarm has loaded the runtime.
- `TTSSystemPlaybackController` owns MediaPlayer API integration and publication of transport & now-playing metadata for lock screen and Control Center transport.
- `TTSAudioShareController` owns the Home card's share state for the saved audio: making the file through `TTSShareableAudioFile`, the preparing state the share button shows, and the file handed to the share sheet, which clears it when it closes.
- `AudioModeCoordinator` is the only owner allowed to arbitrate dictation-versus-TTS transitions and to enforce the copied-text playback gate before new TTS starts.
- the keyboard playback transport is intentionally split:
  - center logo toggles pause/resume for active playback
  - cancel and speak stop active playback completely
  - shared playback transport state is carried through `ttsState`, `ttsIsPaused`, and `ttsPlaybackProgress`
  - the keyboard logo ring reads shared playback progress and overlays an indigo transport arc on top of the yellow ring
  - dictation indicator animation remains separate from copied-text playback transport state
- the trademark-protected keyboard logo implementation must stay visual-only:
  - proprietary drawing, layout, and animation stay in `KeyboardLogoBarView.swift`
  - state application, transport/accessibility mapping, and other non-visual behavior must live in `KeyVox Keyboard/Core/Transport/KeyboardTransportDisplayState.swift`, not under `Views/`

### PocketTTS Install Rules

- PocketTTS is split into one shared `PocketTTS CoreML` runtime install plus independently downloaded voice prompt installs.
- every voice plays at the same loudness: `KeyVoxTTS` applies each voice's `KeyVoxTTSVoice.playbackGainDecibels` to its speech, so the app, the Speak AU, and shared Speak audio all hear the same level; a voice's bundled preview is its playback at that gain
- Settings downloads the shared Speak engine by itself; the user chooses and downloads a voice separately, on the full-screen voices screen the Speak Voice card opens. The voice sections stay hidden until the shared engine is ready, and only one install runs at a time.
- Home and the shared Speak setup surface request a combined first-use install, but this remains two ordered jobs: install the shared engine first, then start the queued selected voice.
- deleting the shared PocketTTS runtime removes the entire PocketTTS install root, including any downloaded voices
- repairing the shared PocketTTS runtime, from the voices screen, Home, or the setup card, clears only the runtime's own directory and install manifest before downloading again, so downloaded voices stay installed; an unfinished download is continued instead, as the Speak Download Policy below describes
- the selected playback voice is persisted in `AppSettingsStore`; a saved voice the app no longer offers reads back as Theo (`alba`), and the usual selection rule then moves to an installed voice if Theo is not installed
- when the manager starts, it deletes the installed files of any voice the app no longer offers (`PocketTTSModelManager+RemovedVoices.swift`), and the keyboard counts only the voices it lists as supported, so a removed voice is never treated as installed
- when the manager starts, it also deletes the engine folders an earlier version installed that are no longer in `PocketTTSModelSource.engineFiles` (`PocketTTSModelManager+UnusedEngineFiles.swift`), after taking them out of the install manifest, so the engine stays installed and nothing downloads again; an engine whose install is not finished is left alone until the next start
- download sizes shown for the engine and for a voice come from the file sizes in `PocketTTSModelCatalog`, so they match the real download; install validation still depends on the manifest-backed artifact set
- user-started PocketTTS downloads must pass through the shared download confirmation path with separate copy for the shared Speak engine, individual voices, and combined first-use engine-plus-voice setup
- bundled voice preview clips are app resources and are intentionally separate from downloadable PocketTTS voice assets
- the downloaded PocketTTS runtime artifacts and voice prompts are not bundled in the repository; the runtime remains a third-party licensed model asset, each voice from `PocketTTSModelSource` carries the license of the recording it was made from (credited per voice in `THIRD_PARTY_NOTICES.md`), and the voices KeyVox makes itself are licensed by KeyVox under CC BY 4.0

### Runtime Structure Rules

- `PocketTTSModelManager` is split by concern into `PocketTTSModelManager.swift`, `PocketTTSModelManager+BackgroundLifecycle.swift`, `PocketTTSModelManager+InstallLifecycle.swift`, `PocketTTSModelManager+RemovedVoices.swift`, `PocketTTSModelManager+UnusedEngineFiles.swift`, and `PocketTTSModelManager+Support.swift`.
- Speak background download ownership is split by concern:
  - `PocketTTSBackgroundDownloadCoordinator.swift` owns Speak job reconciliation and artifact preparation.
  - `PocketTTSBackgroundDownloadCoordinator+Transport.swift` adapts shared transport handoffs into Speak scheduling.
  - `PocketTTSBackgroundDownloadCoordinator+TransportDelegate.swift` handles transport events and claims completed temporary files into Speak staging.
  - `PocketTTSBackgroundDownloadCoordinator+DownloadState.swift` owns persisted artifact state changes.
  - `PocketTTSBackgroundDownloadCoordinator+Scheduling.swift` advances sequential foreground work.
  - `PocketTTSBackgroundDownloadCoordinator+RateLimit.swift` owns HTTP 429 retry timing and retry scheduling.
  - `PocketTTSBackgroundDownloadJob.swift` and `PocketTTSBackgroundDownloadJobStore.swift` own the durable Speak job and its atomic JSON persistence.
- `PocketTTSEngine` reaches synthesis through the `PocketTTSEngineRuntime` protocol, which its runtime factory builds for the installed assets, so tests can verify runtime creation, preparation, compute-mode requests, and unload behavior without instantiating real Core ML assets. The runtimes are:
  - `InProcessPocketTTSEngineRuntime`, the app's own `KeyVoxPocketTTSRuntime`; playback never counts on its speed in the background, and it loads nothing for a prewarm
  - `SpeakAUPocketTTSRuntime`, synthesis in the Speak AU extension, which keeps speed in the background; compute-mode requests change nothing there
  - `FallbackPocketTTSEngineRuntime`, which `AppServiceRegistry` builds on the other two
- the Speak AU host side lives in `Core/TTS/SpeakAU/`: `SpeakAUConnection.swift` is the connection to the extension's process, `SpeakAUClient.swift` is the one that hosts the extension and exchanges its messages, `SpeakAUPocketTTSRuntime.swift` is the runtime over it, `SpeakAUStreamCancellation.swift` marks a request's stream as no longer read, `SpeakAUError.swift` says why the extension could not prepare or synthesize, and `FallbackPocketTTSEngineRuntime.swift` falls back from it
- `TTSManager` is split by concern into `TTSManager.swift`, `TTSManager+Playback.swift`, `TTSManager+State.swift`, `TTSManager+RuntimeUnload.swift`, `TTSManager+Prewarm.swift`, `TTSManager+BackgroundSpeedLoss.swift`, `TTSManager+SystemPlayback.swift`, `TTSManager+AppLifecycle.swift`, `TTSManager+Loudness.swift`, `TTSManager+AudioSharing.swift`, `TTSManagerPolicy.swift`, and `TTSPlaybackProgress.swift`
  - `TTSManager+RuntimeUnload.swift` owns Speak Timeout scheduling, including for paused playback, cancellation on new playback and when paused playback runs again, memory-warning unloads, asset-invalidation unloads, and debug unload-reason logging. Whether the runtime is warm is not published, so an unload announces a `TTSManager` change for the views that show it.
  - `TTSManager+Prewarm.swift` owns the Speak AU prewarm when the app becomes active.
  - `TTSManager+BackgroundSpeedLoss.swift` owns the handoff when a synthesis stops keeping speed in the background partway.
  - playback progress is published from `TTSPlaybackProgress`, apart from `TTSManager`'s other published state, because it changes many times a second; it also carries the live seek timeline (`TTSLiveSeekTimeline`: samples played, generated, the seekable end, and the running total) while live playback can seek. Only the playback bar's replay and live feeds (`TTSReplayProgressScrubber`, `TTSLiveProgressScrubber`, both drawing the one `TTSPlaybackScrubber`) observe it, so the rest of Home does not redraw on every progress update. `TTSManager.playbackProgress` reads and writes it for the system playback controls and the keyboard bridge.
  - the background safety progress is published only when it changes, since the coordinator reports it on every frame and buffer.
  - `TTSManager+SystemPlayback.swift` should stay as the TTSManager-facing adapter layer that translates internal playback state and events into system playback intent, assembles metadata, and decides when the system surface should update.
- `TTSPlaybackCoordinator` is split by concern into `TTSPlaybackCoordinator.swift`, `TTSPlaybackCoordinator+Lifecycle.swift`, `TTSPlaybackCoordinator+Scheduling.swift`, `TTSPlaybackCoordinator+Progress.swift`, `TTSPlaybackCoordinator+AudioSessionActivation.swift`, `TTSPlaybackCoordinator+AudioSessionOrder.swift`, `TTSPlaybackCoordinator+ComputeRunway.swift`, `TTSPlaybackCoordinator+BackgroundSpeedLoss.swift`, `TTSPlaybackCoordinator+FadeOut.swift`, `TTSPlaybackCoordinator+LiveSeek.swift`, `TTSPlaybackCoordinator+LiveSeekPace.swift`, `TTSPlaybackCoordinator+ReplaySeek.swift`, `TTSPlaybackCoordinator+SeekTransition.swift`, and `TTSPlaybackCoordinatorBufferingPolicy.swift`
- live seek is split into `TTSLiveSeekPolicy.swift` (how far a seek may move live playback), `TTSLiveSeekTimeline.swift` (where live playback stands, for the Home bar), `TTSLiveSeekPaceMeter.swift` (measures the synthesis's pace batch by batch), `TTSPlaybackCoordinator+LiveSeekPace.swift` (turns that pace into the longest wait for audio still ahead), and `TTSPlaybackCoordinator+LiveSeek.swift` (moves playback to the new sample)
- what keeps a live or replay seek from clicking is split into `TTSSeekTransition.swift` (the crossfade into the audio at the new spot and how far ahead running playback hands over), `TTSSeekHandover.swift` (the sample of the player node's clock the new audio takes over at and where each later buffer goes on that clock), and `TTSPlaybackCoordinator+SeekTransition.swift` (starts a hand-over on the running player node)
- the compute runway of a synthesis that keeps its speed in the background is split into `TTSSynthesisComputeMeter.swift` (measures the request's costs from its frames), `TTSSynthesisComputeCosts.swift` (the measured costs), and `TTSComputeRunwayPolicy.swift` (the audio those costs ask playback to hold)
- `AudioBluetoothRoutePolicy.swift` stays separate from both recorder input preference resolution and TTS playback lifecycle code so Bluetooth route-family mapping remains isolated and testable.
- `TTSSystemPlaybackController.swift` is the concrete platform integration layer that performs `MediaPlayer` API calls, remote command configuration, and transport / now-playing metadata publication.
- system playback coordination and metadata assembly belong in `TTSManager` / `TTSPlaybackCoordinator`; platform-specific side effects belong in `TTSSystemPlaybackController.swift`, not in view code or app lifecycle routing
- `KeyVoxPocketTTSRuntime` is split by concern into runtime orchestration, asset loading, warm-up, compute-mode control, and stream generation files under `Packages/KeyVoxTTS/Sources/KeyVoxTTS/KeyVoxPocketTTSRuntime/`
- text cleanup policy for copied-text playback belongs in `PocketTTSTextNormalizer.swift`, not back inside chunk-planning logic

### PocketTTS Runtime Lifetime Rules

- PocketTTS runtime preparation is driven by playback and by `TTSManager`'s prewarm of the Speak AU extension, never by `AppServiceRegistry`.
- `PocketTTSEngine.prepareIfNeeded()` creates and prepares the runtime for installed assets, then marks the runtime prepared.
- When the app becomes active, `TTSManager` prewarms unless playback is active, the Speak Timeout is `Immediately`, the runtime is already prepared, or a prewarm is already running: `PocketTTSEngine.prewarmOutsideApp(voiceID:)` has the Speak AU extension load the engine and the selected voice and warm them up, then marks the runtime prepared.
- Only the Speak AU extension is prewarmed, because its memory is not the app's; when it cannot prepare, nothing is loaded in the app in its place.
- A prewarm no playback used is released on the Speak Timeout with reason `prewarmUnused`, like a finished playback; a playback that started during the prewarm schedules the unload when it ends.
- `PocketTTSEngine.unloadIfNeeded()` releases the runtime, clears the prepared flag, and clears loaded asset identity so the next generation rebuilds from the current installed assets. Releasing a Speak AU runtime has the extension free its models once no stream still holds the runtime.
- Foreground/background compute-mode changes may only run against an existing prepared runtime.
- Immediate compute-mode request helpers are hints for already prepared runtimes; they must not instantiate or prepare the runtime by themselves.
- Runtime unload after playback must follow `AppSettingsStore.speakTimeoutTiming`: `Immediately` unloads on replayable-audio readiness, explicit stop, finish, or error; timed presets keep the prepared runtime warm until the selected timeout expires; `Never` keeps the runtime warm indefinitely after playback or a prewarm has loaded it.
- Paused playback whose audio is all generated starts the Speak Timeout with reason `playbackPaused`, the same way ended playback does, from the pause or from the end of the generation when that comes later; it is cancelled when playback runs again (`handlePlaybackResumed()` or `handlePlaybackStarted()`), never by the resume request alone, so a pause that calls a waiting resume off keeps it and a generation that ends while a resume waits leaves none behind. Changing the Speak Timeout while playback is paused and fully generated applies the new setting to it. Playback paused while it is still generating keeps the runtime, since the request still takes its compute-mode requests through it. A resume after the timeout has unloaded the runtime plays the audio the coordinator already holds and needs no runtime.
- Changing Speak Timeout from `Never` to a timed preset must immediately replace indefinite retention with the selected timeout for an already warm, inactive runtime.
- Starting a new generated Speak request cancels any pending timed runtime unload and starts a new timeout window after that playback ends.
- Memory warnings and PocketTTS shared-model or voice asset invalidation must unload immediately regardless of the user-selected Speak Timeout.
- Warm-runtime UI indicators must represent only that the PocketTTS runtime has cleared the cold-load path; they must not imply first audio is ready, and `Never` must not show its indefinite-warm indicator until the runtime is actually warm.

### Speak AU Synthesis and Fallback Rules

- `SpeakAUClient` instantiates the Speak AU extension out of process and every call waits for the extension's answer, so callers run it off the main thread; calls from several threads at once are safe, which lets a cancel through while a long poll waits. A gone process drops the connection, so the next request or preparation starts the extension again.
- A connection whose process went away since it was made is only found out by sending on it. `SpeakAUPocketTTSRuntime` sends a preparation and a new request through `SpeakAUConnection.sendStartingExtensionIfNeeded`, which connects again and sends once more, so both run in a new extension process instead of falling back. A preparation whose process goes away while it is still preparing starts the extension once more and prepares there. A request already running is not started again: its stream fails and resumes on the fallback.
- `SpeakAUPocketTTSRuntime` sends each request with its own request ID and long-polls its frames until the request is done or failed; cancelling the stream cancels the request in the extension.
- `KeyVoxPocketTTSRuntime` runs the same models on the CPU in every compute mode; the mode is what playback follows and what each frame reports. Never load a PocketTTS model with Core ML GPU compute units: Core ML writes a copy of the weights to storage on every load.
- Compute-mode requests change nothing in the Speak AU extension; `FallbackPocketTTSEngineRuntime` keeps the requested mode and hands it to the app's runtime when it makes one.
- `FallbackPocketTTSEngineRuntime` falls back to `InProcessPocketTTSEngineRuntime` when the extension cannot start, prepare, or start a request, and when a request's stream fails partway, as when the extension's process goes away. `SpeakAUError` is never shown to the user.
- A request cut off partway resumes in the app's runtime from the first chunk it had not finished, through `startingChunkIndex`, leaving out as much of that chunk's audio as already went out, so nothing is skipped or heard twice; that chunk's last batch stays, even empty, so the chunk still ends.
- A request cut off after every chunk finished just ends, and a request the app cancelled is not resumed.
- The request's stream holds its runtime until it ends, so the engine releasing the runtime partway does not end the request early.
- Once fallen back, a `FallbackPocketTTSEngineRuntime` stays on the app's runtime and reports it through `hasFallenBack`. `PocketTTSEngine.prepareIfNeeded()`, which starts every request, lets go of a runtime that fell back and makes a new one, so the fallback lasts for the request it happened in and the next request tries the extension again.
- A request that starts while the app is not active skips the foreground compute-mode request and asks for background continuation right after `prepareIfNeeded()`, which only loads the models, and before the voice is prepared, the first step that runs them. `FallbackPocketTTSEngineRuntime` hands that mode to a fallback it already made during preparation and keeps it for one it makes later, so a fallback that takes over at the start runs background-safe from its voice prefill on.
- A request that falls back partway reports it through `TTSEngine.makeAudioStream`'s `onBackgroundSpeedLost` before any of its later audio, and the rest of the request runs in the compute mode that returns.
- `TTSManager.handleSynthesisLostBackgroundSpeed()` handles that report: the coordinator stops treating the synthesis as one that keeps speed in the background and drops its background-safe state, so playback follows the in-app rules from there. In the foreground the rest runs in foreground mode. Already in the background, it hands off the way leaving the app does: started playback whose queued runway is not background safe pauses, playback that has not started waits for the app, and the rest runs background-safe.
- Under memory pressure the extension frees its models only when no preparation is running and no request is still waiting for the app to read it to its end; the poll that reports a request done lets it go.

### Playback Start and Background Safety Rules

- copied-text playback has one startup behavior, with no user-facing mode switch: it starts early and must use deterministic buffering and deterministic background-safety calculation rather than reactive guessing
- a synthesis that keeps its speed in the background (`synthesisKeepsSpeedInBackground`) starts on a compute runway measured from the request itself, never on fixed speed factors or fixed cushions:
  - every frame reports its chunk's compute through `KeyVoxTTSChunkCompute`: the text prefill steps (one for each token) and their time, the time and audio generated so far, the most prefill steps any later chunk runs, the most generation that can run between two batches, and the most audio the request can still generate, each unfinished chunk counted at its generation limit
  - playback has to hold the longest wait for audio still ahead at the measured costs — the largest remaining prefill at the costliest measured prefill step, plus the most generation between two batches at the costliest measured generation — and, when chunks come slower than they play, the extra compute time of the most audio the request can still generate on top
  - playback starts at any batch on the costs of every batch delivered so far, or as a chunk finishes on the costs of whole chunks
  - playback is background safe as soon as it starts, because leaving the app does not change that synthesis's compute
  - leaving the app before playback starts lets playback start in the background, and resuming from a pause does not wait for more buffer, since a pause only adds to it
  - frames that report no compute leave nothing to measure, and playback then waits for the whole stream
  - the runway holds as long as the rest of the request costs no more per step than the costliest step already measured in it and no later chunk comes slower than playback or than the slowest chunk measured; no fixed margin stands in for that condition. A chunk never generates past its generation limit, so audio that runs longer than estimated stays covered
  - the in-app synthesis keeps the `TTSPlaybackCoordinatorBufferingPolicy` rules unchanged
  - when the synthesis falls back partway to the app's own runtime, playback follows the in-app rules from there (see Speak AU Synthesis and Fallback Rules)
- replay is treated as a separate transport state and should not reuse live-stream background-safety badge meaning
- live transport status should surface blue for background-safe playback and green once the current request has finalized into replay-ready audio
- replay-ready persistence happens when stream generation completes, not only when audible playback has fully drained

### Playback Rules

- copied-text playback requests are serialized through `KeyVoxTTSRequest`
- the `Speak Anywhere` App Intent plays text passed in without the containing app, through the app's own playback owner running in the background; it stays running until that request plays, counting Speak's replay of the same text and voice under the earlier request, so the system keeps the app alive, and reports a run made while a recording or Speak command is still starting, with or without text, or a request that stops before it plays, as an error the Shortcuts app shows; the app would drop a start made then, so such a run is never handed to it
- run without text, as the Speak in KeyVox App Shortcut (titled KeyVox Speak before Speak Anywhere) and shortcuts made before Speak Anywhere run it, the intent stages the `keyvoxios://tts/speak-anywhere` route and continues in the containing app, which reads the clipboard in front and plays it as `keyvoxios://tts/start` does
- Speak starting selects the Home tab, where its controls are, except when the Speak Anywhere action starts it, with or without text, while a Speak Anywhere setup is on screen (the steps opened from Speak settings, or a Speak sheet that includes them, counted by `SpeakAnywhereSetupPresence`): the setup asked for the run, so the person stays in it. Every other Speak start still selects Home, also while a setup is on screen
- whenever Speak cannot start a new Speak yet, the intent stages the route with the text as a shared request and continues in the containing app, which shows why
- keyboard-initiated playback stages the request in shared storage and uses the containing app as the synthesis owner
- share-extension initiated playback also stages the request in shared storage and uses the containing app as the synthesis owner
- phase-one monetization allows two free new copied-text playback generations per local calendar day before the one-time unlock is required
- `KEYVOX_BYPASS_TTS_FREE_SPEAK_LIMIT` bypasses that daily-generation gate for development and testing only
- replay remains free for already generated playback and must not consume daily free uses
- only new copied-text playback generations are gated; replay, pause, resume, scrubbing, replay restore, transcript viewing, and sharing the saved audio remain outside the monetization gate
- playback-preparation progress is deterministic: it reports how much of the buffer playback starts on is ready; leaving the app is handled once playback has started or that buffer is ready, and ignored before then
- Home preparation UI keeps the stop button in a native loading-spinner state until preparation progress crosses the visible-progress threshold, then fades in the progress slot.
- the success haptic for playback preparation completion fires once per new generation, as the start buffer is scheduled to play
- the last completed rendered playback is cached independently of the clipboard and may be replayed later from the Home tab
- that saved audio can be shared from the Home card through the system share sheet as an M4A file (`TTSShareableAudioFile`): AAC at the encoder's highest bit rate for one channel at Speak's sample rate, written off the main thread into one temporary file that each share replaces. The file is named `KeyVox Speak - <voice> - <yyyy-MM-dd HH.mm.ss>.m4a`: the voice as the person sees it and the time the Speak was made, in the device's time zone and written the same way in every language and region
- the share button shows only while the saved audio belongs to the Speak on show (`TTSManagerPolicy.canShareSavedPlayback`): nothing is active, or the active request is the one the audio was saved from. While a new Speak is still being generated, the audio saved from the one before it is not shareable
- a share whose file could not be made gives the warning haptic and opens no sheet
- paused replay state, including sample offset, is durable across app relaunches
- replay transport uses a dedicated scrubber while cached replay is active
- only a drag that starts on the playback bar's thumb seeks, and the thumb follows the finger from where it was; a tap, or a drag that starts elsewhere on the bar, leaves playback where it is; only the thumb takes touches, so a scroll that starts elsewhere on the bar on the Home card scrolls Home; the reader's dock sits below the reader's page, not over it, so the bar there has no scroll behind it
- a scrub released at a new position gives one light haptic from the one playback bar, so the Home card and the reader's dock both give it; nothing plays during the drag, and nothing when the scrub is released within the settling tolerance of where it began
- live playback of a synthesis that keeps its speed in the background (`synthesisKeepsSpeedInBackground`) shows the playback bar on Home in place of the status row, seekable while generating; the in-app synthesis gets the bar only for replay once its playback has finished
  - the live bar shows the audio played, a lighter fill for the audio generated so far, and a thumb; its length is the coordinator's running total estimate (`totalEstimatedPlaybackSampleCount`) until generation finishes, then the real length, and it eases to a new length instead of jumping
  - a seek back may reach any generated sample; a seek forward stops at the safe edge `generated − max(activeRequiredStartSampleCount, activeSilentStartSampleCount, liveSeekCurrentLongestWaitSampleCount)`. Playback kept up from the start lead with the whole request still to generate, so while the synthesis keeps its pace the audio left ahead of the playhead is exactly that lead
  - every batch of such a synthesis measures its own pace (`TTSLiveSeekPaceMeter`): its generation cost is the compute since the previous batch of its chunk over the audio it made, so a slowdown partway through a chunk shows in the next batch, and its prefill cost is the current chunk's own. The batch that ends a chunk is not measured, since it also carries the step that ends the chunk, which makes no audio. From that pace the coordinator keeps the longest wait for audio still ahead (`liveSeekCurrentLongestWaitSampleCount`: a later chunk's text prefill plus the most generation between two batches, through `TTSComputeRunwayPolicy.longestWaitSampleCount`)
  - while the synthesis keeps the pace playback started at, that wait stays within the start lead and the edge's lead is the start lead. A slower batch grows the lead by what its pace needs, and the next batch at a faster pace brings it back; a slower text prefill shows once the next chunk has run its prefill. The shortfall over the rest of the request and the slowest cost ever measured are not part of a seek's lead
  - the playhead itself always stays reachable. Once generation is complete, a seek may reach the last generated sample, as for replay, and the thumb is held at the seekable end while dragging
  - no start rule, buffering constant, or background-safety rule changes for a seek
  - a seek reschedules the kept samples (`activePlaybackSamples`) from the new sample and keeps scheduling incoming frames after them; buffers replaced by the seek no longer count toward the queue or the finish. A paused playback stays paused, and the elapsed time the system playback controls show follows the new position
- a seek never cuts the waveform, for live playback and replay alike (`TTSPlaybackCoordinator.seekLivePlayback` and `seekReplay`):
  - while playback is running, the player node is not stopped. The seek picks one sample of the node's clock two output render periods (`AVAudioSession.ioBufferDuration`) ahead of what the node has rendered, and schedules the audio at the new spot to interrupt at exactly that sample; its first 10 ms crossfade from the audio that plays at that sample, so the old audio runs into the new one sample for sample with no gap
  - stopping the player node or the engine while audio plays cuts the waveform at whatever sample is playing and leaves tens of milliseconds of silence, which is the click a seek used to make
  - after such a hand-over every buffer, the kept samples and the frames that arrive later, is scheduled at its own sample on the node's clock (`TTSSeekHandover`), because the node drops buffers queued without a time together with the audio the hand-over replaces; a buffer that arrives after the audio ran out plays a lead ahead instead of being cut short
  - the playback position counts from the hand-over sample (`playedSampleCount(atPlayerSampleTime:)`), so it reads the new spot from the moment of the seek, and a seek straight after another waits for the first one's crossfade to play
  - with nothing playing (paused, or not started yet) the seek restarts the player node from the new sample and the audio fades in from silence; a paused live seek also stops the paused engine, which otherwise plays the last moment of the old audio on resume
  - replay that is restarted rather than sought (`replayLastPlayback`: replay from the start, resume of a paused replay, the rebuild after a route change) still rebuilds the engine and fades in from silence
- a pause and a stop of running playback never cut the waveform either (`TTSPlaybackCoordinator+FadeOut.swift`), for replay and for both live synthesis paths:
  - `beginFadeOut` schedules a 10 ms fade to silence of the audio that plays two render periods ahead, interrupting at that exact sample of the player node's clock, so what is playing runs into the fade sample for sample and the player node then holds nothing
  - the player node and the engine halt only once the output has played the fade: the samples until the fade ends plus four render periods (`TTSSeekTransition.fadeOutPlayedSeconds`), about 140 ms at the usual render period. Halting them while audio plays is what cut the waveform, and a paused engine also played the last moment of the old audio on resume. The halt is one pending completion (`pendingFadeOutCompletion`, `pendingFadeOutTask`) that runs when the fade has played or as soon as something else needs playback halted
  - `pause()` marks playback paused and reports it at once; its position is the sample the fade began at. When the fade has played, replay stops its player node and engine as before, and live playback stops them and schedules its kept samples (`activePlaybackSamples`) again from that sample, so `queuedSampleCount` is exactly the generated audio less the paused position; the halt then publishes the playback progress and the background safety that queue gives. Resume starts the engine again and the audio fades in from silence at the paused sample
  - a live frame that arrives while a pause fades out is kept in `activePlaybackSamples` and scheduled with the kept samples when playback halts
  - `resume()` waits for the fade of the pause before it. A pause that comes during that wait calls the resume off (`canPausePlayback` stays true for it), and so does a stop, so playback stays paused or stopped
  - `stopFadingOut()`, which `TTSManager.stopPlayback` uses, stops playback at once: every count, the session, and the cancelled callback are done before it returns, and only the player node, the engine, and the audio session deactivation wait for the fade. Playback started afterwards is never touched by it: its start halts a fade still in progress, and its session activation waits for the deactivation
  - during a stop fade playback counts as stopped: a live seek, a pause, and a resume are refused
  - every start of playback begins with `stop`, which halts a fade still in progress at once. `replayLastPlayback` waits for the fade first; the latest replay start waiting wins, and a stop during the wait calls it off. A new synthesis (`play`) does not wait
  - with nothing playing (not started, already paused, or the engine not running) a pause and a stop halt at once as before
  - a stop always stops the player node, playing or not: a paused player node does not count as playing but still holds the audio it would resume with, and the next playback (a new request or a replay) would play that audio first and run past the length it shows
  - where the running iOS release activates and deactivates the session asynchronously, each call completes some time after it is made, and one still under way lands after any made in the meantime: a deactivation from an earlier stop would stop the engine a newer playback's activation started, so playback would hang with nothing heard. Every audio session operation therefore runs one at a time, in the order it was asked for (`enqueueAudioSessionOperation`, `TTSPlaybackCoordinator+AudioSessionOrder.swift`): the whole setup of each playback, replay, resume, and engine restart (`configureAudioSession(for:)`), each deactivation after a stop or a finish, and the paused hand-off while dictation's session is kept
  - a setup whose playback was called off by a stop or a newer start before its turn leaves the session alone. A stop during a setup's turn queues its deactivation after that setup, so it lands after the setup's activation and, in playback mode, the session ends up off (while dictation's session is kept it stays on, as with any stop); a newer start's setup queues after the older one's and after the stop that called it off, so nothing from the older start lands on it. A playback or replay called off during its own setup returns before it starts the engine, and a resume called off by a stop while its engine restart waits for its turn does not resume
  - the paused hand-off while dictation's session is kept belongs to the playback that paused: when that playback is stopped or replaced before the hand-off's turn (a stop during the pause's fade-out, or while the hand-off is queued), the hand-off is skipped, so dictation's session is left as it was
  - a new synthesis or replay whose setup fails (session activation or engine start) reports it through `onPlaybackFailed` only while it is still the current playback: the failure of one called off meanwhile never reports on what replaced it
- lock screen and Control Center transport must stay enabled for active replay playback through public `MediaPlayer` APIs only
- live stream transport in system playback controls is play/pause only, also when Home can seek live playback; replay transport may expose elapsed time, duration, and scrubbing
- a system play or play/pause command acts only while Speak offers its playback in the system controls (playing, paused, or a finished replay still shown there). `MediaPlayer` describes a command's enabled flag as whether its button is enabled and tappable, so Speak does not rely on it: a command that arrives after a stop, such as the play a car or headset sends when it connects over Bluetooth, is ignored in `TTSManager+SystemPlayback.swift` and never replays the last audio
- a paused replay scrub must restamp paused replay state without rebuilding a live autoplaying transport
- `TTSManager` consumes a free daily speak only after the new PocketTTS generation has successfully begun, not on button tap alone
- no free speak is consumed while the TTS free-speak bypass runtime flag is enabled
- `AudioModeCoordinator` must remain the transition owner for:
  - start dictation
  - start copied-text playback
  - pause/resume/replay playback
  - stop playback

### Warm Dictation and TTS Interaction

- when dictation is already warm, TTS may use a recording-preserving playback audio-session mode
- the post-TTS handoff keeps recent-TTS state in shared IPC so the keyboard can choose the right warm-start grace period
- Bluetooth-aware warm-start behavior is keyboard-facing policy only; the containing app still owns actual recorder and TTS session transitions

### Home Routing Rules for TTS

- TTS starts coming from the keyboard or URL routes must move the containing app back to the Home tab before the copied-text playback UI becomes active
- `AppTabRouter` is the shared tab-selection source of truth for that behavior
- the same coordinator path must enforce the copied-text playback gate for Home, keyboard, URL, App Shortcut, and share-driven TTS starts so shortcuts cannot bypass the daily limit

### Background Download Rules

Dictation, Speak, and Vibes have separate model-family coordinators. Each family uses the reusable `ResumableDownloadTransport` through its own coordinator while retaining its own catalog, persistence, staging, installation, retry, and public-state policies.

#### Reusable Handoff Transport

`ResumableDownloadTransport` is the shared mechanism for production-speed foreground downloads plus continued background transfer.

Rules:

- each model family receives its own transport instance and unique background-session identifier; tasks from one family must never cancel, replace, or reconcile against another family
- transport and underlying URL session creation must be serialized so one app process cannot create duplicate sessions for a family identifier
- task identity is the universal `jobID` plus `artifactID` descriptor stored in `URLSessionTask.taskDescription`, which also marks a task that continues an earlier one
- the foreground session uses the default URLSession configuration so an active-app download follows the normal foreground network path
- the background session enables launch events, waits for connectivity, uses the App Group container, and remains non-discretionary when started while the app still has foreground execution time
- foreground-to-background handoff begins on `.inactive`, not after `.background`; waiting until `.background` can cause iOS to treat newly created background transfers as discretionary and leave them parked
- background-to-foreground handoff begins on `.active`
- handoff cancels source tasks with `cancel(byProducingResumeData:)`, stores their resume data, and has the owning family recreate the work in the destination session without resetting persisted aggregate progress
- `ResumableDownloadResumeDataStore` keeps the resume data of handed-off, failed, and system-cancelled tasks in a file next to the family's job, so a retry continues where the last attempt stopped, also after a relaunch; families create tasks only through `makeDownloadTask(for:from:in:)`, which claims it
- resume data is removed as it is handed out: used a second time, the system would append to a partial file that has changed since and complete a corrupt download
- resume data that leads to another address than the artifact's current one is discarded, so a changed catalog never continues old bytes
- a resumed request goes straight to the address the first one was redirected to, which can expire: when the server refuses it, or its host cannot be reached, the transport requests that artifact from its beginning once, within the same attempt and without reporting a failure; a failure of that fresh request is the family's to handle
- that restart and the family's own scheduling can overlap: the transport remembers each artifact's latest task, so an artifact never downloads twice at once
- a server without byte-range support answers a resumed request with the whole file, and the transport reports `didStartFromBeginning` whenever an artifact's bytes arrive from its start, so the family's recorded progress matches what is being downloaded
- `startJob(_:)` makes a job the only one that may have tasks and resume data, and cancelling a family's work leaves none: a task that fails or is refused afterwards starts nothing and stores nothing, and `makeDownloadTask(for:from:in:)` returns nothing for that job, while a job started right after the cancellation is left alone; families call `startJob(_:)` before they first suspend
- the system keeps the partial file of an unfinished download in the app's temporary directory and never deletes it: cancelling a family's work, or starting another job, removes the partial files along with the resume data; resume data that cannot be saved, as on a full disk, is dropped with its partial file; at launch, before any download starts, `ResumableDownloadLeftovers` removes partial files that no family's stored resume data names, such as that of a download the app was closed in the middle of or that ran out of space
- a server can mishandle a byte range, which only an integrity check notices: Dictation, Speak, and Vibes jobs that continued a file (`redownloadsWhenDamaged`) then download everything again once, on their own; a second failure, and one of a file that arrived in one piece, is reported
- lifecycle changes that occur during a handoff are serialized; after the current transition finishes, the transport immediately follows the newest requested phase
- the owning family must synchronously move a completed URLSession temporary file into its own staging location during the completion callback
- the transport must not select install paths, define artifact order, interpret HTTP retry policy, mutate a family’s persisted job, or finalize an installation
- a configured download server should honor byte-range requests, or every handoff and retry starts its file again
- all three families rewrite their persisted job for progress alone only once it has moved by the shared `ResumableDownloadProgressStep`, one percent of the whole download; failures, finished files, and finalization changes are always saved at once. Speak and Vibes also show progress at that step, while Dictation shows it as it arrives
- the abstraction supports simultaneous downloads across model families because each family has an independent instance and session namespace; it intentionally does not add multi-job support within one family
- the transport is reusable across independent download families without owning or coupling their model-specific behavior

#### Speak Download Policy

- `PocketTTSBackgroundDownloadJob` persists the target, dynamic artifact URLs, byte counts, per-artifact state, `retryNotBefore`, finalization state, and optional queued voice
- the active job is stored as `Models/tts/pockettts/background-download-job.json`; final engine and voice locations remain `Models/tts/pockettts/Model/` and `Models/tts/pockettts/Voices/<voice>/`
- foreground Speak transfer schedules one artifact at a time, matching the original foreground behavior and avoiding a burst of resolver requests
- background Speak transfer schedules the remaining persisted artifact set into the Speak background session so iOS can continue it while the app is suspended
- moving between sessions preserves the previously recorded byte count when URLSession briefly reports a smaller task-local value, preventing visible progress from dropping during handoff; an artifact that starts from its beginning again counts from there
- HTTP 429 responses persist their retry date from `Retry-After` or `RateLimit`; the coordinator recreates the retry task in the background session instead of failing the entire install immediately
- Retry (`repairSharedModelIfNeeded()`, `repairVoiceEnsuringSharedModel(_:)`, `repairVoiceIfNeeded(_:)`) continues the stored job when artifacts are still missing and its artifacts are the ones `PocketTTSModelCatalog` offers, and queues the voice that this Retry asked for; without such a job, after a failed installation, and after a catalog change it clears the target's own files and downloads from scratch
- download completion is not installation completion: staged artifacts are finalized only while the app is active
- shared-engine finalization writes and validates the existing manifest at the existing model root; voice finalization writes and validates the selected voice root
- a Settings shared-engine request ends after engine finalization; a combined Home/setup request then starts its explicitly queued voice download
- there is no legacy foreground fallback path: active downloads use the foreground side of the reusable transport and inactive downloads use its background side

#### Vibes Download Policy

- `LocalRewriteBackgroundDownloadJob` persists the fixed Vibes artifact identity, remote URL, expected byte count, transfer progress, task identity, error, and finalization state
- the active job is stored as `Models/rewrite/background-download-job.json`
- the installed model remains `Models/rewrite/qwen2-5-0-5b-instruct/`, and incomplete work remains under `Models/rewrite/.staging/qwen2-5-0-5b-instruct/`
- Vibes owns a dedicated transport instance and background session named `com.cueit.keyvox.vibes-download.background-session`; it does not reuse or cancel Speak or Dictation tasks
- an active-app request uses the foreground session, `.inactive` begins the handoff to the Vibes background session, and `.active` hands an unfinished transfer back to the foreground session
- persisted completed bytes never decrease when a recreated URLSession task initially reports a smaller task-local byte count, except when the transport reports that the artifact started from its beginning
- a retry continues the failed job when its transfer failed, and starts a new job after a failed checksum or a changed catalog
- app activation serializes job reconciliation and restart so repeated active events cannot schedule duplicate tasks for the same persisted job
- a fresh download first compares the model's size with the free space reported by `ModelManager.defaultFreeSpaceProvider`, counting a leftover staged artifact as free because staging is cleared before the transfer; with too little space nothing is requested, the shared low-space message is shown, and an earlier failed job records it. Unknown free space does not block the download, and resuming an unfinished job is not checked
- a completed URLSession temporary file is moved into Vibes staging during the delegate callback; non-2xx HTTP responses become download failures instead of staged integrity failures
- download completion is not installation completion: SHA-256 validation, manifest creation, and installation remain foreground-owned, and a failed one runs again only after a retry or the next activation, except that a damaged continued download is replaced at once
- finalization builds the complete artifact and manifest in staging before atomically replacing an existing installed model, preserving the current valid installation if replacement fails
- delete and repair cancel only Vibes-owned URLSession tasks, clear the Vibes job, and retain the existing user-facing install-state flow
- there is no legacy foreground downloader: both foreground and background transfers use the reusable transport

#### Dictation Download Policy

`ModelBackgroundDownloadCoordinator` owns Dictation’s reusable foreground/background transport integration. Its responsibilities follow the same extension-file structure as Speak and Vibes:

- `ModelBackgroundDownloadCoordinator.swift` owns Dictation job reconciliation, artifact preparation, cancellation, and the family-specific transport instance
- `ModelBackgroundDownloadCoordinator+Transport.swift` adapts transport handoffs into Dictation artifact scheduling
- `ModelBackgroundDownloadCoordinator+TransportDelegate.swift` handles transport events and claims completed temporary files into Dictation staging
- `ModelBackgroundDownloadCoordinator+State.swift` serializes persisted job and artifact mutations and publishes state changes
- `ModelBackgroundLiveDownloadProgress.swift` keeps the progress of the running tasks since the last save in memory, and brings a job read from disk up to it

Rules:

- each model download is tracked inside a single persisted job carrying a stable UUID, its `modelID`, per-artifact state, and a monotonic aggregate progress floor
- the active job remains stored at `Models/model-download-job.json`; incomplete artifacts remain under `Models/.staging/<model-id>/`, and final Whisper and Parakeet locations are unchanged
- every URLSession task uses the shared `jobID` plus artifact-relative-path descriptor so multi-artifact Dictation jobs can be reconciled independently
- Dictation retains the existing `com.cueit.keyvox.model-download.background-session` namespace and never reuses or cancels Speak or Vibes tasks
- an active-app request uses the foreground session, `.inactive` begins the handoff to the Dictation background session, and `.active` hands unfinished artifacts back to the foreground session before recovery continues
- persisted per-artifact bytes and aggregate progress never decrease when recreated URLSession tasks initially report smaller task-local values, except when the transport reports that the artifact started from its beginning
- between saves, progress moves only the live progress, which the coordinator announces through `liveProgressDidChange` and `ModelManager` shows without reading the persisted job or validating the installed models; every state change goes through the persisted job, which first takes in the live progress, so what is on show never falls back to the last save. Progress from a task the job was not saved with is itself a state change
- rediscovered foreground or background tasks are resumed on relaunch, not just relabeled
- missing tasks are demoted back to `.pending` so the manager can restart them
- completed temporary files are moved into Dictation staging during the delegate callback; non-2xx HTTP responses become download failures
- finalization remains foreground-owned even when downloads finished in the background, and a failed one runs again only after a retry or the next activation, except that a damaged continued download is replaced at once
- a retry continues the persisted job when its download failed, and starts a new job when the install failed, since the downloaded files have left staging by then
- app activation must attempt interrupted-download recovery on the first relaunch after a kill
- only one model download/install may be active at a time on iOS
- there is no legacy coordinator-owned downloader: both foreground and background transfers use the reusable transport

Important force-quit nuance:

- iOS will not transparently continue a user-force-quit app's background transfer work
- the correct behavior is to restart or resume the persisted job on relaunch
- this is why `ModelManager.handleAppDidBecomeActive()` and `ModelBackgroundDownloadCoordinator.synchronizeWithSystemTasks()` exist

### Failure Policy

- user-facing model errors collapse to actionable install/repair messages
- failed installs schedule a background repair task
- `deleteModel(withID:)` unloads the targeted lifecycle owner before artifact deletion
- delete must cancel any active background job for the same model before clearing persisted job state and removing rooted install directories
- `repairModelIfNeeded(for:)` clears partial state and performs a clean reinstall when validation is not ready, but must not interrupt another model’s active download/install

## Promotion Campaign Contract

- `KeyVoxPromotions` owns campaign manifest decoding, remote retrieval, cached and bundled fallback, platform/version/date eligibility, choosing the leading campaign, and persisted state.
- The manifest is read leniently so later additions never break app versions already shipped: a campaign that cannot be read, fails validation, or repeats an earlier ID drops alone, never the whole manifest. An unreadable icon becomes the app icon; unreadable sharing is left out, along with any translation's share title; a translation that cannot be read drops that language alone. A `showWhile` that cannot be read drops its campaign, so an unknown condition never lets a campaign show. A manifest is rejected only when its `schemaVersion` is missing or differs or its campaign list cannot be read; additions keep the version.
- A campaign's button is a web page or a named app screen. `IOSPromotionScreen` lists the screens the iPhone app opens (Keyboard settings, Keyboard settings at Classic Theme or Compact Keys, Keyboard languages, Keyboard toolbar, and the iPhone Settings app), and a campaign naming any other screen is not shown. `IOSPromotionScreenOpener` opens Settings pages through `AppTabRouter.openSettings(path:)`; a Keyboard settings page opened at a section scrolls it up once the screen has appeared and glows it once.
- A campaign shows only while every fact in its `showWhile` holds. `IOSPromotionFact` reports the iPhone facts from `AppSettingsStore` (one typing language, the default keyboard theme, Compact Keys off) and from `AppHingePresence` (the device has a hinge), and `AppServiceRegistry` passes each change to `PromotionCenter.updateFacts`, which re-selects without a relaunch. The package sees only the fact names, never the settings or device behind them.
- A campaign with `hideAfterAction` stops showing once its button is used: `IOSPromotionCard` reports the use to `PromotionCenter.recordAction(forCampaignID:)`, which remembers it in `PromotionStateStore` for that namespace. A `dismissible` campaign's card shows a close button in its corner; using it eases the card down and fades it out, then hides the campaign the same way through `PromotionCenter.dismissCampaign(withID:)` while the carousel's neighbor glides into place and its height eases (`IOSPromotionCloseAnimation`). The debug flags above can show used campaigns again or forget their use.
- `PromotionCenter.campaigns` lists every campaign the user can browse in manifest order and `PromotionCenter.currentCampaign` is the one that leads: the first campaign the user can make go away (a close button, or a button that hides it) leads, in manifest order; once only lasting campaigns are left, they take turns leading, passing the turn on each cold launch, when a new `PromotionCenter` starts with a turn saved by an earlier launch; nothing passes it while the app runs. Both are injected into the app environment. `HomeTabView` shows them in `IOSPromotionCarousel`, which opens on the leading campaign, and lets the user swipe or tap a page dot, without duplicating campaign selection rules. The carousel's height follows its cards as they move, and Home holds it through `ScrollBottomHold`, so a carousel getting shorter while Home is scrolled to the bottom moves only the page dots, never the content above it.
- App activation requests a manifest refresh. The repository caches a successful remote response for a later center initialization; the current center keeps the campaign selected from its startup manifest.
- Preview configuration uses a separate defaults namespace so preview selection does not mutate production campaign state.
- Campaigns may carry `localizations` keyed by language code. `IOSPromotionCard` shows `PromotionCampaign.copy(forLanguage:)` for the app's current language and falls back to the base wording; app versions that predate the field ignore it.

## Dictionary, Style, and Sync Contract

The containing app owns live dictionary and style state, while the dictation pipeline remains shared.

### Dictionary Rules

- `DictionaryStore` is created with the App Group-backed base directory
- `TranscriptionManager` observes dictionary entries and refreshes the post-processor plus the currently selected provider’s hint prompt
- only visible, persisted dictionary entries participate in prompt generation and post-processing; the shared engine does not merge hidden app or product entries
- hint prompts are bounded to the newest entries, up to `200` phrases and `1200` characters

### Shared Post-Processing Rules

`KeyVoxCore` owns the shared post-processing order used by iOS and macOS.

Current order:

1. normalize literal email text before dictionary matching
2. apply dictionary matching using the entries supplied by the persisted user dictionary
3. normalize lightweight idioms and spoken colons
4. group spoken quantity forms before math normalization
5. normalize math expressions through the split math normalization helpers
6. apply list formatting when enabled
7. run late cleanup for laughter, character spam, provider asterisk artifacts, time expressions, dates, email boundaries, website/domain casing, and numeric grouping
8. run render-mode whitespace cleanup, sentence capitalization, spoken punctuation (question mark, exclamation, period, full stop, and comma), terminal-time punctuation completion, removal of model-generated literal ellipsis artifacts, and the all-caps override

Model ellipsis artifact removal runs after continuation casing has been resolved, leaves spoken ellipses intact, and keeps a single space where removing an artifact would otherwise join two words.

`TimeExpressionNormalizer` is the single owner of compact numeric time shaping. Meridiem matches that continue an already colon-separated number must be ignored so compact inputs such as `810 PM` normalize once to `8:10 PM`, never a second time to `8:10:00 PM`. A dotted number before a part of the day becomes a time unless `NumberMeaning` reads it as the value of something.

### Style Rules

- `autoParagraphsEnabled` and `listFormattingEnabled` are app-owned toggles
- `StyleTabView` is the current user-facing surface
- the runtime injects those values into the shared `DictationPipeline` at transcription time

### KeyVox Vibes Rules

KeyVox Vibes is the iOS user-facing name for the style rewrite feature.
The reusable implementation package remains `KeyVoxStyleRewrite`, matching the same branded-app-surface / technical-package split used by KeyVox Speak and `KeyVoxTTS`.

Current styles:

- `None`: bypasses style rewrite and inserts the normal post-processed dictation text.
- `Casual`: local LoRA cleanup. It removes clear filler except the word `like`, preserves slang, profanity, grammar, meaning, lists, and paragraph breaks, and formats clear numbers, dates, money, and percentages.
- `Polished`: local LoRA copyedit. It performs a medium readability pass that removes spoken filler and false starts, converts `ain't` to standard English, preserves meaning, structure, lists, and paragraph breaks, and uses numerals where appropriate.
- `Chill`: casual local LoRA cleanup plus deterministic formatting. The casual adapter performs the cleanup pass, then `ChillHeuristicFormatter` lowercases and applies the limited-punctuation Chill output shape.

Ordering is intentionally `None`, `Casual`, `Polished`, `Chill`.
The Style tab remains named `Style` because it also owns list and paragraph settings; the feature card inside the tab is branded `KeyVox Vibes`.

The keyboard extension can also change the selected vibe from the Vibes key.
That selector must use `StyleRewriteStyle` from `KeyVoxStyleRewrite` for ordering and display names so the keyboard does not duplicate style labels or identifiers.
The keyboard writes `KeyVox.SelectedVibe` in the App Group defaults and posts the shared Vibes selection-change Darwin notification.
The containing app observes that notification and refreshes `AppSettingsStore.selectedVibe` from shared defaults so the Style tab reflects keyboard-side changes.
Tap changes only the selected Vibe.
Before the local trial starts or the unlock is owned, selecting a paid Vibe from the Style tab must leave the selected Vibe as `None` and present the app-owned KeyVox Vibes intro sheet.
Before access is active, tapping the keyboard Vibes key emits the keyboard's medium no-op haptic and opens `keyvoxios://vibes/open`; the keyboard does not cycle to a paid Vibe.
Before the local Vibes model is installed, tapping the keyboard Vibes key keeps the selected Vibe resolved to `None`, emits the medium no-op haptic, and opens `keyvoxios://vibes/model-recovery`.

The containing app owns access-aware recovery routing for that URL: unlocked users receive the model-gated continue recovery, active-trial users receive the Scene C install recovery with remaining-trial context, and users without active access enter the trial-start intro path. The keyboard must not choose those scenes itself.
Vibes access requires `KeyVoxVibesPurchaseController.canUseVibes`; model-backed rewrites also require a ready local rewrite model and the required adapter.
When access is unavailable or an active local trial expires, the resolved selected Vibe is forced to `None`.
Long press may change the latest untouched KeyVox dictation insertion by reading the latest artifact, asking the containing app to regenerate from the original base text when a model-backed Vibe is needed, and replacing the active insertion.
The keyboard does not transform arbitrary selected host-app text because the iOS text proxy can provide incomplete selected/context text.
The keyboard still does not own prompt configuration, general rewrite policy, local rewrite model loading, recording, or app-level artifact creation.

The keyboard Lists key writes `KeyVox.ListFormattingEnabled` in App Group defaults and posts the shared list-formatting Darwin notification.
The containing app observes that notification and refreshes `AppSettingsStore.listFormattingEnabled` so the Style tab remains in sync.
The keyboard Paragraphs key writes `KeyVox.AutoParagraphsEnabled` in App Group defaults and posts the shared auto-paragraphs Darwin notification.
The containing app observes that notification and refreshes `AppSettingsStore.autoParagraphsEnabled` so the Style tab remains in sync.
The keys use the same symbols as the Style tab and show setting state through icon tint instead of a permanently pressed toggle state.

### Style Rewrite Package Ownership

`Packages/KeyVoxStyleRewrite` owns reusable transform mechanics:

- `StyleRewriteStyle` and `StyleRewriteDictationConfiguration` define style identifiers, display names, descriptions, and request construction.
- `TextTransformRequest` carries base text, style identifier, instructions, prompt wrapper, context token limit, expected output expansion ratio, safety margin, and optional maximum response tokens.
- `TextTransformResult` carries final text, style identifier, duration, applied flag, chunk count, per-chunk timings, typed error summaries, and processing mode metadata.
- `TextTransformChunkPlanner` budgets every model call as instructions + prompt wrapper + input chunk + expected output + safety margin.
- chunk planning prefers semantic boundaries first, then word-level splits when a segment exceeds budget.
- `StyleRewriteTextTransformTokenCounter` uses conservative approximate token counting for local model chunk planning.
- `StyleRewriteTextTransformer` owns chunk execution through an injected chunk responder, full fallback policy, style-specific processing modes, Casual cleanup metadata, deterministic output repair, prompt-leak fallback, and the Chill cleanup-plus-heuristic path.
- `StyleRewritePromptLeakGuard` falls back to the original base text when generated output leaks significant prompt/instruction text.
- `SkippedPassageRestorer` compares every model reply with its dictated chunk before `OutputRepair`. A long stretch that is missing and not said again near by is rewritten once more by itself and joined back in; the dictated words go back when that fails or skips again. A stretch never starts or ends inside an amount. A spoken number or spelled code the reply wrote out in its place is not missing. A complete rewrite makes no second model call.
- `OutputRepair` runs deterministic post-model repair after the local model touches text.
- `PunctuationRepair` preserves punctuation facts before more specific fact repair runs. `DeletedPhraseCommas` removes a comma next to words the model removed only when word roles show the sentence runs on without it.
- `TerminalPunctuationBoundaryRepair` preserves source-backed terminal `!` and `?!` boundaries across model rewrites and Chill heuristic formatting.
- `DictatedNumberAgreement` puts the dates, clock times, shared scales, and self-corrected numbers the model wrote correctly into the dictated text, so the address, money, and number repairs after it leave them alone. `SpokenCentsAgreement` lets the rewrite decide whether a number said after an amount is its cents.
- `AddressFactRepair` preserves source-backed address facts before money and number repair.
- `NumberEvidence` is the shared factual number evidence source used by general number repair and money repair.
- `SpokenDecimal` reads a decimal said in words with every word of its whole part.
- `SpelledNumberGrammar` limits how far one spelled-out number can run, so `RepairNumberParsing` only asks the slower number formatter about phrases it may accept; the formatter still decides the value.
- `NumberEvidenceRepair.repair` coordinates factual number preservation in unsupported currency -> changed -> deleted -> separator order, with `NumberSeparatorEvidenceRepair` owning decimal-vs-time separator evidence after changed/deleted number repair runs. It keeps the separator the model chose unless the dictation shows a decimal, such as the value of something (`NumberMeaning` in `KeyVoxLinguistics`) or a unit, a percent, or a word about money behind the number, or a time, such as the hour something happens at. It uses the shared linguistic analyzer and no system date detector.
- `UnsupportedCurrencyEvidenceRepair` checks every number that has a currency nobody dictated. It keeps the currency, with the dictated amount, only when `DictatedMoney` finds the number is money: it does not count or name something, and a word about money (`MoneyWords`) or a dictated price is in its sentence, or in the one before when the sentence of the number has no subject of its own. Any other number stays as said, with the words of a part (`SpokenFraction`) that belong to it. It leaves an amount alone when the dictated one can only be partly read, such as digits with a letter behind them.
- `DictatedCurrencyRepair` runs before the money repair and writes the dictated currency (`DictatedCurrency`) when the rewrite shows another one. `SpokenUnit` reads every word of a currency, such as the name of its country. A word that several currencies share, such as cents, does not decide it, and an amount said with its own currency never takes the one of another.
- `MoneyFactRepair` owns currency-specific repair while relying on shared number evidence for amount values; currency-unit lookup uses lemma evidence when available and the token surface as the deterministic fallback. `SplitPriceRepair` joins a dictated price the model wrote as two. `MoneyDriftRepair` matches every number the rewrite shows with the dictated number it stands for (`SpokenNumber`, `WrittenPrice`) and replaces only prices that were not dictated. It changes nothing when a dictated number without a match has no single value.
- `APStyleNumberRepair` owns AP-style number presentation only after factual number evidence has been repaired. `NumeralContext` keeps the model's digits for clock times, room and road numbers, measurements, and parts of longer figures.
- `ChillHeuristicFormatter` owns deterministic Chill casing and punctuation after optional local-model cleanup.
- `DictationUtteranceArtifact` and `DictationTextVariantArtifact` are package-owned serializable models so the app can cache the latest utterance without inventing iOS-only artifact shapes.

`Packages/KeyVoxLocalInference` owns reusable local model mechanics:

- `LlamaLocalLanguageModel` wraps llama.cpp local inference for GGUF chat models and optional LoRA adapters.
- the iPhone and iPad binary in `llama.xcframework` is rebuilt from the llama.cpp release source with the CPU kernels in `Artifacts/llama-patches`. They use dotprod where the processor has it and round exactly as the released binary. `Artifacts/check-llama-ios-rounding.sh` checks that.
- generation requests can use either a raw prompt or a system/user chat prompt.
- model loading is cached per `LlamaLocalLanguageModel` instance, explicit prepare can load the model and adapter before generation, and each generation clears llama memory before running.
- `LlamaContextSize` owns the context size: a load creates a small context that fits an ordinary dictation, and a generation whose prompt plus maximum output needs more recreates only the context, up to `contextTokenLimit`, and re-attaches the adapter. The limit still decides chunking and the prompt-too-long check.
- a failed growth releases the model, so the next request loads it again; on the GPU it first reloads on the CPU, as a failed load does.
- the package installs quiet llama logging, supports task cancellation, attaches LoRA adapters, performs prompt-too-long checks, uses greedy decoding, exposes load/prefill/decode/total timing metrics, and supports explicit unload.
- on iPhone and iPad, `GuessedReplyWriter` writes the same reply in less time. It guesses the next tokens from the source text with `GuessedReplyDraft` and lets the model check up to 15 guesses in one pass. `ggml_backend_cpu_set_exact_small_batches` gives every token the scores it gets when read alone, so a guess stays only if the model would have written it. The rest is taken out of the model's memory again, and passes get smaller while guesses fail. Processors without dotprod and the simulator write one token at a time.
- only Apple silicon Macs with every layer on the GPU draft whole replies (`DraftedReplyWriter`), which guesses from `SourceTextDraft`; the two ways of guessing are separate.
- on iOS the runtime starts with no Metal device registered, because ggml compiles its Metal kernels for every registered device and inference there runs only on the CPU.
- `LlamaBackendFunction` finds functions that only the patched llama library has. Whisper exports the same ggml names, so a direct ggml call can reach whisper's copy instead.

`Packages/KeyVoxVibesAdapters` owns bundled KeyVox-trained adapter assets:

- `KeyVoxVibesAdapterCatalog` exposes typed descriptors for Polished and Casual adapters.
- adapter descriptors include adapter kind, adapter ID, filename, and compatible base model ID.
- adapter resources live under `Resources/Adapters`, are copied by SwiftPM, and resolve through `Bundle.module`.
- this package owns product-specific adapter artifacts; `KeyVoxLocalInference` remains a generic local inference runtime.

### Dictation Pipeline Style Hook

The shared `KeyVoxCore` dictation pipeline owns the stable hook point:

1. provider inference returns raw text
2. post-processing produces the canonical base text, including shared provider-artifact repair
3. the app-provided `processOutputText` closure may transform that base text
4. Caps Lock casing override is applied after transformation
5. final text is recorded and inserted

When the caller configures an output delivery handler, the pipeline delivers the final text as `DictationPipelineOutputDelivery` with the caller-supplied utterance ID and selected style identifier instead of calling the paste closure. `TranscriptionManager` uses that path, publishes a delivery only when it matches the active utterance, and passes the same ID to the keyboard so later latest-insertion changes bind to the matching artifact.

`DictationPipelineResult` exposes the utterance ID, the provider-reported language code, raw provider text, base text, selected pre-Caps final text, selected final text, inference duration, transform duration, transform applied flag, selected style identifier, transform chunk count, transform errors, transform processing mode, and paste duration.
This keeps the keyboard insertion path unchanged while still making speed-profile and artifact data explicit.

Failure policy:

- no selected request, `None`, unavailable local rewrite model, missing required adapter, generation failure, prompt-too-long, prompt-leak detection, or required full fallback inserts the post-processed base text
- chunk-level failures that do not require full fallback use the base text for only the failed chunk and record the error
- model errors must never replace user dictation with an error or diagnostic string

### iOS KeyVox Vibes Runtime Ownership

`StyleRewritePipelineCoordinator` is the iOS adapter between `TranscriptionManager` and `KeyVoxStyleRewrite`.
It owns:

- reading the selected Vibe from `AppSettingsStore`
- building `TextTransformRequest` values through `StyleRewriteDictationConfiguration`
- invoking the app-owned local style rewrite transformer
- translating `TextTransformResult` into `DictationPipelineTextProcessingResult`
- writing latest-utterance artifacts through `StyleRewriteLatestArtifactStore`
- answering keyboard restyle requests through the same transformer path, from the app's IPC request or from the Transcription AU extension's restyle message
- forwarding prewarm calls through the transformer contract, and release calls once neither a dictation nor a keyboard restyle needs the model

`LocalRewriteModelManager` is the containing-app owner for the local Vibes rewrite base model.

- current base model: `Qwen2.5-0.5B-Instruct`
- current source repository: `Qwen/Qwen2.5-0.5B-Instruct-GGUF`
- current artifact: `qwen2.5-0.5b-instruct-q4_k_m.gguf`
- expected installed artifact size: `491,400,032` bytes
- install readiness requires the model file plus `install-manifest.json` with matching model ID, artifact filename, expected SHA-256, and installed SHA-256
- delete invalidates the installed local model and asks the local inference service to unload
- Settings exposes the main `KeyVox Vibes AI` download/delete/repair card beneath the KeyVox Speak row
- Vibes Scene C exposes a compact install card when the model is not ready, using sheet-owned download confirmation before starting a user-requested download

LoRA adapter ownership:

- adapters are resources in `Packages/KeyVoxVibesAdapters/Sources/KeyVoxVibesAdapters/Resources/Adapters`
- Polished uses `polished-alpha-029-lora.gguf`
- Casual and Chill share `casual-alpha-10-lora.gguf`
- adapter URLs resolve from `KeyVoxVibesAdapters` first, with installed-directory fallback for development/repair paths
- a missing required adapter is a model-load failure for that Vibe, not permission to silently run a different prompt path

`LocalRewriteInferenceService` owns the app-local inference cache.

- it builds `LlamaLocalLanguageModel` with the installed base model URL and requested adapter URL
- it keeps one cached model identity at a time, keyed by base model URL plus adapter URL
- it unloads when the local rewrite model is invalidated or when the Vibes model is released after a dictation or a keyboard restyle

`LocalStyleRewriteTextTransformer` maps style requests into local inference:

- Polished maps to the polished adapter and the short polished LoRA system prompt
- Casual maps to the casual adapter and the short casual LoRA system prompt
- Chill maps to the casual adapter and the short casual LoRA system prompt before deterministic Chill formatting
- prewarm maps the selected Vibe to the same adapter as generation and calls local inference prepare without producing text
- release cancels any pending prewarm task and unloads the local rewrite inference cache
- local generation uses the style request context limit, two CPU threads, two batch threads, and a batch token cap up to 512
- debug logs use `[StyleRewriteLocal]` and include prewarm load/cache state plus generation style, chunk index, adapter label, load state, input/output tokens, prefill/decode/total timing, and decode tokens per second

`StyleRewriteLatestArtifactStore` persists one latest utterance in App Group defaults under the style rewrite artifact key.
The artifact includes the utterance ID, raw provider text, post-processed base text, selected inserted text, selected pre-Caps text, selected style identifier, deterministic paragraph/list variants, variant text/timing/errors, inference duration, transform duration, and creation date.
When providers supply audio-derived paragraph and inline text, deterministic paragraph variants preserve those forms so the keyboard can apply paragraph changes later without inferring sentence breaks locally.
The keyboard consumes this artifact for long-press Vibes revert/restyle, paragraph/list deterministic swaps, and Caps Lock reversal on the latest untouched KeyVox dictation insertion, and only when the artifact's ID matches the utterance ID published with that insertion's transcript.

### KeyVox Vibes Purchase Ownership

`KeyVoxVibesTrialPolicy` is the shared source of truth for the local Vibes trial duration.

- the policy is compiled into the containing app, keyboard extension, and iOS tests
- app and keyboard trial gates must read the policy instead of duplicating duration constants
- UI copy that displays the total trial length derives from this policy

`KeyVoxVibesTrialRemainingTimeFormatter` owns display formatting for Vibes trial durations.

- remaining time uses adaptive units: days and hours while days remain, hours and minutes below one day, and minutes below one hour
- zero-value units are omitted
- units are written by `DateComponentsFormatter` in its abbreviated style, so each language gets its own unit abbreviations
- the total trial length is returned as a day count (`fullDayCount(for:)`) so the surrounding sentence can use plural forms
- views own their own surrounding sentence copy and call the formatter only for the formatted time value

`KeyVoxVibesPurchaseController` is the containing-app owner for Vibes access.

- the unlocked product identifier is `com.cueit.keyvox.vibes.unlocked`
- the product is a non-consumable unlock named `KeyVox Vibes Unlock`
- the local trial starts only when the user taps `Try Now`
- trial resets are handled by versioning the trial-start defaults key, not by clearing intro, interaction, unlock, model, or selected-Vibe defaults
- `canUseVibes` is true only while the unlock is owned or the local trial is active
- trial expiration immediately resolves selected Vibe to `None`
- unlock state, trial start date, intro state, and interacted state are app-local defaults, not iCloud-synced settings
- model-recovery presentation differs by access state: an active trial with missing Vibes AI opens Scene C directly with the install card and remaining-trial context, while an unlocked user with missing Vibes AI opens the unlock scene directly with a model-gated continue CTA

`KeyVoxVibesIntroController` owns cold-launch intro scheduling.

- Vibes follows the same delayed cold-launch philosophy as KeyVox Speak
- Vibes never presents over onboarding, return-to-host, or recording launch flows
- when KeyVox Speak and KeyVox Vibes both want the same eligible launch, Vibes presents first and Speak is deferred to the next eligible launch
- a usage-only Scene B presentation path is kept available for future help/info entry points

`KeyVoxVibesSheetView` owns the shared Vibes sheet shell.

- intro mode shows scenes A, B, and C
- when Vibes AI is installed, each intro scene shows `Try Now` and starts the local trial as before
- when Vibes AI is missing, scene A advances with `Get Started`, scene B advances with `Next`, and scene C keeps `Try Now` disabled until install readiness arrives
- info mode shows the usage refresher with a `Vibe Now` CTA that dismisses the sheet for already-unlocked users
- Scene C owns the inline Vibes AI install card and routes user-started downloads through the sheet-level confirmation overlay
- active-trial missing-model recovery starts on Scene C and swaps the first detail subtitle to the same remaining-trial semantic used by the Style tab card
- unlock mode normally shows the usage refresher scene and the unlock scene with a dynamic App Store price button
- direct unlock-scene recovery is reserved for missing-model paths that should skip the refresher page: expired trials without the model still purchase from the unlock scene, while already-unlocked users get a `Continue` CTA that stays disabled until Vibes AI is ready
- per-sheet restore checks the Vibes entitlement
- when a mode shows more than one scene, the sheet shows the app's `AppPageIndicator` above the bottom actions instead of the system page dots; tapping a dot moves straight to its scene with the same animation as the CTA's scene changes, and the dots fade in with the bottom actions, the last step of the sheet's entrance
- sheet text wraps instead of truncating at every text size, and the large page titles stop growing at the largest standard text size, where the longest translated title word still fits on its own line, so no word breaks across lines

Settings restore is shared across KeyVox Speak and KeyVox Vibes.
The restore card remains visible until both unlocks are owned.

`KeyVoxVibesAccessMatrix` is the semantic source of truth for the Style tab Vibes card.

- inputs are Vibes access state, local Vibes AI install state, and the selected Vibe
- outputs are main-card content, visible card control, card action, destination start, destination dynamic text class, and destination CTA class
- tests assert the matrix semantics instead of raw UI copy so copy edits do not break behavior coverage
- the Style tab maps the matrix output back to user-facing copy and controller calls

### KeyVox Vibes AI Settings Surface

`SettingsTabView+VibesAI` owns the release-facing `KeyVox Vibes AI` card.

- the card lives on the Settings screen directly below the KeyVox Speak row
- not-installed copy tells the user to install Vibes AI first and includes the pinned approximate size
- ready copy confirms Vibes AI is installed and ready
- download requests set the shared `PendingDownloadConfirmation.keyVoxVibesAI` value before `LocalRewriteModelManager.downloadModel()` starts
- ready state exposes a destructive delete action through the shared deletion confirmation path
- failed state exposes repair through the local rewrite model manager
- downloading and installing states show status text, a right-aligned yellow percentage, and `ModelDownloadProgress`
- the progress area measures its own height and collapses after a delay so completion does not snap the card closed

### Keyboard App Settings Runtime Ownership

`KeyboardAppSettingsStore` owns keyboard-side settings that mirror containing-app settings:

- reads and writes `KeyVox.SelectedVibe` from App Group defaults
- derives display text from `StyleRewriteStyle`
- cycles through `None`, `Casual`, `Polished`, `Chill` only when Vibes access and local Vibes AI readiness are both available
- posts the shared Vibes selection-change Darwin notification
- exposes Vibes platform availability as always true now that the Foundation-only gate is gone
- exposes Vibes access state from app-local unlock/trial defaults and the shared Vibes trial duration policy so locked keyboard taps open the containing-app Vibes sheet instead of changing selection
- checks local Vibes AI install readiness from the rooted model artifact and manifest so missing-model taps open the dedicated model-recovery route instead of cycling
- reads and writes `KeyVox.ListFormattingEnabled` from App Group defaults
- posts the shared list-formatting Darwin notification so the containing app refreshes its settings UI
- reads and writes `KeyVox.AutoParagraphsEnabled` from App Group defaults
- posts the shared auto-paragraphs Darwin notification so the containing app refreshes its settings UI
- reads and writes `KeyVox.AutoCapitalizationEnabled` and `KeyVox.AutoCorrectionEnabled` from App Group defaults when toggled from their optional keyboard toolbar buttons, and posts the shared auto-capitalization and auto-correction Darwin notifications so the containing app refreshes its Keyboard settings UI (both settings stay device-local and are never synced)
- reads Compact Keys availability from `KeyVox.CompactKeysEnabled`, defaulting to enabled
- reads and writes the separate `KeyVox.CompactKeysActive` presentation preference, defaulting to the full keyboard
- reads, but never writes, `KeyVox.SplitKeyboardEnabled`, defaulting to enabled, and reads and writes `KeyVox.SplitKeyboardActive`, defaulting to split, writing it when two fingers split or join the keyboard
- reads, but never writes, the other shared keyboard typing settings and `KeyVox.LeftHandedKeyboardLayoutEnabled`, using the same defaults as `AppSettingsStore`: Open on 123 and the left-handed number pad default off, and every other typing setting defaults on
- reads, but never writes, the typing languages and layouts the containing app saved (`typingLanguageSelection(catalog:)`), and reads and writes the language the keyboard last typed in (`lastTypingLanguage`)
- reads, but never writes, `KeyVox.KeyboardTheme` through `KeyboardThemeID.resolved(rawValue:)`, so a missing or unknown value resolves to the KeyVox theme
- reads, but never writes, the typeface chosen for pages in the app (`KeyVox.App.SpeakReaderFont`, as the shared `PageFont`), which the Clips drawer shows the user's words in; a missing or unknown value is the default typeface
- reads, but never writes, the toolbar layout the containing app saved under `KeyVox.KeyboardToolbarLayout` (`toolbarLayout`), through `KeyboardToolbarLayoutStorage`, so nothing saved, or a saved layout that breaks the rules, gives the default layout
- reads the containing app's `KeyVox.App.HasCompletedOnboarding` flag from App Group defaults

`AppSettingsStore` owns the containing-app Compact Keys availability toggle. Turning availability off must also clear `KeyVox.CompactKeysActive`, so enabling the feature again never revives a stale compact presentation.

`AppSettingsStore` also owns the Split Keyboard toggle (`splitKeyboardEnabled`, on unless the user turns it off). Turning it back on also writes `KeyVox.SplitKeyboardActive` as split, so the keyboard shows split again even if the user had pinched it together; turning it off leaves that value as it was. The Split Keyboard card also holds, under a thin divider, the Left-Handed Number Pad toggle (`leftHandedKeyboardLayoutEnabled`, `KeyVox.LeftHandedKeyboardLayoutEnabled`, off unless the user turns it on), which puts the split keyboard's number pad at the grid's left edge; the toolbar reads it only for its starting layout (see Toolbar Layout).

`AppSettingsStore` also owns the keyboard typing settings shown on the Keyboard settings screen: Auto-Capitalization, Auto-Correction, Enable Caps Lock, Predictive Text, Swipe Typing, Emoji Keyboard, the period shortcut, and Open on 123. Like the other typing toggles, Swipe Typing is on unless the user turns it off. They are device-local App Group values that the keyboard reads directly through `KeyboardAppSettingsStore`, including each time it resolves a field's typing traits; Auto-Capitalization and Auto-Correction can also be toggled from their optional keyboard toolbar buttons, which update the local defaults, notify `AppSettingsStore` through Darwin notifications, and refresh the active field's typing traits (shift state and predictions) without resetting the typing page or session.

`AppSettingsStore` owns the keyboard's typing languages (`keyboardTypingLanguages`, in space-bar order) and the layout chosen for each (`keyboardLetterLayouts`), saved as the user chose them. `KeyboardTypingLanguageSelection` resolves what the keyboard types in from them and the languages the keyboard bundles: languages it does not bundle are dropped, a layout the language does not offer gives its default, and nothing saved that is bundled gives the bundled language iOS shows the bundle in (`KeyboardTypingLanguageSelection.systemFallbackLanguage`: `Bundle.main.preferredLocalizations`, matched from the user's preferred languages, so Spanish (Mexico) gives `es-419` and Japanese gives the development localization), else the first bundled language. The app and the keyboard extension ship the same localizations, so both resolve the same default, and the onboarding keyboard language step opens on it. The containing app does not bundle the typing data, which is about 29 MB per language, so it reads the list of bundled languages and their layouts from the keyboard extension's copy through the typing package's `KeyVoxTypingLanguageCatalog` product (`KeyboardBundledTypingLanguages`), which reads each language's `language.json` and nothing else.

The Keyboard settings screen's Languages row, between the typing toggles and the Toolbar card, pushes the keyboard's Languages settings screen (`KeyboardLanguagesSettingsView`), which holds every language setting in two cards. The screen's content (`KeyboardLanguagesSettingsContent`) is shared with the onboarding keyboard language step, so both show the same cards, video, warning line, and language list. The Languages card shows the typing language by name when there is one and how many there are when there are several, with a Change button that opens the shared language list full screen with multiple selection (`KeyboardLanguagesScreen`), and, however many languages there are, a description under them saying that choosing more than one lets the user switch between them from the keyboard anytime. The Layout card under it stays one row with one Change menu however many languages there are: with one language it shows that language's layout and the menu lists the layouts the language offers in Apple's order, default first, and a language with one layout shows it without the menu; with several it is titled Layouts, shows a description in place of the layouts, and the menu lists every language in space-bar order with its layout under its name, where a language that offers more than one layout opens its own layouts and a language with one layout cannot be opened. Language names come from `Locale` in the language the app shows (`KeyboardTypingLanguageName`), with the region in parentheses for a regional variant. Each layout shows by the name the system's own Keyboard settings show for it (`KeyboardLetterLayoutName`), not by its file's name: the names are the iOS 27.2 Settings app's `KeyboardLayouts` strings (`KeyboardSettings.bundle`), `QWERTY`, `AZERTY`, `QWERTZ`, and `Dvorak` unchanged and the language-specific layouts as the layout and its language joined by an en dash, such as `QWERTZ – German` for `QWERTZ-German` and `QWERTY – French` for `QWERTY-Accents`, translated in the app's string catalog with the system's own wording for each of the app's languages. No two bundled layouts share a name, so the name alone tells them apart, as in the system's settings; a layout no name is written for shows its identifier.

While more than one language is selected (`KeyboardTypingLanguageSelection.switchesLanguages`, the same rule that lets the keyboard's space bar switch languages and show the language code), a looping video of the keyboard sits above both cards, with no card of its own (`KeyboardLanguageSwitchVideo`), in which a yellow dot slides across the space bar and the key tiles flip to the next layout and back while the toolbar and dictation button stay still, and the centered yellow warning line (`InlineWarningRow`) "Slide across the space bar to switch languages." sits below both cards. While the language list is open they follow the languages checked in it (`KeyboardLanguagesScreen`'s `onSelectionChange`), before Done saves them, so they are already in place, with no animation, when the list closes. The video's keyboard panel takes the cards' width, except in a scroll view wider than it is tall, such as on the unfolded iPhone Duo, where it would otherwise fill most of the screen: there the panel is kept no taller than 40% of the scroll view's height and centered; taller scroll views keep it at the cards' width. The video (`Resources/KeyboardLanguages/LanguageSwitchHint.mov`, HEVC with alpha) has a VoiceOver description and no caption, since it has no words drawn in.

The shared language list (`LanguageListScreen`) is the dictation language picker and the keyboard languages screen. With single selection, as dictation uses it, one language is checked at a time. With multiple selection the checked languages show first under "Selected", in their order, each with a handle that drags it to another place without unchecking anything; checking a language adds it at the end there, unchecking returns it to the alphabetical list below, which search filters, and Done stays disabled while nothing is checked.

`AppSettingsStore.keyboardTheme` owns the keyboard theme choice, resolved through the same `KeyboardThemeID` fallback and written to `KeyVox.KeyboardTheme`. The Keyboard settings screen's Classic Theme toggle switches it between Classic and KeyVox.

`KeyboardDictationChangeController` owns keyboard-side long-press changes for KeyVox insertions:

- records the latest inserted dictation session from `KeyboardTextInsertionResult` plus `DictationUtteranceArtifact`
- binds the session to the utterance ID published with the transcript and reads the artifact only when its ID matches, so a change never applies a previous dictation's artifact to the current insertion
- when the matching artifact has not been published yet, records the inserted text under the published style identifier, refreshes the session from the artifact once it is readable, and refuses Vibes and paragraph/list long-press changes until then
- treats `None` as the original post-processed base text
- stores the current insertion text, current Vibe, deterministic paragraph/list state, Caps Lock display-transform state, and cached rendered variants
- delegates deterministic paragraph/list state transitions and source selection to `KeyVoxCore.DictationDeterministicVariantResolver`
- delegates paragraph collapse, ordered-list line preservation, and post-rewrite layout adjustment to `KeyVoxCore.DictationDeterministicTextFormatter`
- regenerates Vibe variants from the current deterministic base text through `KeyboardLocalStyleRewriteTextTransformer` rather than morphing from the currently displayed style
- applies paragraph/list long-press changes from deterministic artifact variants outside the KeyVox Vibes entitlement boundary, including persisted paragraph variants captured even when Paragraphs was disabled during recording
- applies Caps Lock long-press changes locally from the current untouched insertion and the artifact's selected pre-Caps text, preserving Caps display state across Vibes and deterministic paragraph/list changes
- accepts a transformer result as usable replacement text even when `applied == false`, because `applied` only means “different from the base request,” not “different from the currently displayed style”
- replaces only when the active insertion still matches the untouched session
- clears the active session on mismatch to avoid data loss
- returns success/failure so the controller can emit success or medium haptics

Long-press rules:

- if the selected Vibe matches the current inserted style, long press reverts to `None`
- if the selected Vibe differs, long press restyles from the original base text
- cached variants replace instantly
- generated variants may temporarily drive the logo indicator into processing state
- if the user edits, deletes, moves away from, or otherwise invalidates the active insertion, long press no-ops
- the mic ignores taps while a change is being applied, so a new dictation waits until the changed text lands

`KeyboardModelAvailability` remains a lightweight file-presence gate for extension UI decisions.
For Vibes AI it only checks the App Group rooted install manifest and GGUF artifact; it does not load, validate, or run the local rewrite model.

`KeyboardLocalStyleRewriteTextTransformer` is the keyboard-side transport for long-press model-backed Vibes rewrites.

- while the containing app's session is running (`KeyVoxIPCBridge.isSessionWarm()`), it writes `KeyVoxStyleRewriteIPCRequest` through `KeyVoxIPCBridge`, waits for the matching `KeyVoxStyleRewriteIPCResponse`, and reports processing mode `app-ipc`
- otherwise it sends the same request to the Transcription AU extension through the keyboard's one `KeyboardTranscriptionAUClient`, starting the extension if it is not running, and reports processing mode `transcription-au`
- both paths give up 30 seconds after the request, and the extension answers with the same `StyleRewritePipelineCoordinator.answerKeyboardStyleRewriteRequest(_:deliver:)` the app uses
- it falls back to the request base text on timeout, cancellation, empty response, or error
- it does not load the local rewrite model or adapters inside the keyboard extension

#### Toolbar Screen

The containing app customizes the keyboard's toolbar on `KeyboardToolbarScreen`, pushed from the Toolbar card of Keyboard settings (`SettingsDestination.keyboardToolbar`). The Scratch and Clips introduction, Scratch's Clip saved card, and the app's Clips drawer push the same screen as a guided visit that adds Clips (`KeyboardToolbarScreen(guiding:)`), onto the introduction's or Scratch's own stack. The picture of the toolbar is the editor, every change saves the moment it happens, and nothing on the keyboard edits the toolbar.

- `AppSettingsStore.keyboardToolbarLayout` owns the saved layout, written to `KeyVox.KeyboardToolbarLayout` in the App Group defaults as `KeyboardToolbarLayoutStorage` saves it; the keyboard reads the same key, and `CloudSyncCoordinator` syncs it (see iCloud Sync Rules). With nothing saved, the store saves the starting layout the first time it loads, so the number pad's hand setting never moves the toolbar afterward; `CloudSyncCoordinator` counts that starting layout as unchanged
- `KeyboardToolbarButton+Catalog` is the one catalog of what the app shows for each button: its name, icon, description, gallery group (`KeyboardToolbarButtonGroup`: Dictation, KeyVox, and Typing, which holds Auto-Capitalization and Auto-Correction), and the extra words the gallery's search matches, plus the VoiceOver names of the three microphone button styles (`KeyboardToolbarMicrophoneStyle.name`); the gallery offers only the buttons that can leave the toolbar (`KeyboardToolbarButton.galleryButtons`), so Settings and the microphone never show there; the preview, the panel, and the gallery all read from it, and a button a later version adds needs only its case, its catalog entry, and its keyboard view
- `KeyboardToolbarEditor` owns the screen's state: the layout it shows, the selected button, the panel's message (`KeyboardToolbarMessage`), the gallery with its highlighted space, search text, chosen chip (`KeyboardToolbarGalleryFilter`: All, New, or one group), and open details, replacing on a full toolbar, the buttons marked New during the visit, and the counted one-off motions the preview plays (`KeyboardToolbarEffects`). Every action — moving, choosing a microphone style, adding, removing, or replacing — applies the shared layout rules in one animated step, saves the result to `AppSettingsStore`, and plays its haptic and VoiceOver announcement. Spaces are counted from the left, as the layout saves them. A button moved one space with the arrows and any button it trades places with slide at the same time. The keyboard's key fills are see-through, so the preview row sits every key on a plate of the tray's own color, which looks the same at rest and hides whatever slides under it, and draws the button last moved with the arrows (`KeyboardToolbarEffects.arrowMovingButton`) over every other, so nothing shows behind or through it. Reset restores the starting layout for the number pad's hand setting
- a layout change the editor did not make came from the user's other device: the preview cross-fades to it, or, while a button is being dragged, when the drag ends
- a guided visit asks the editor for one button the person already chose to add (`KeyboardToolbarEditor.addGuided(_:)`), with no second confirmation. A button already on the toolbar is selected where it is. With an empty space, the button goes into the first one half a second after the screen appears, once it has slid in, with the arrival pop, the glow, the light haptic, and the added announcement, and is selected. On a full toolbar the editor starts a guided replacement (`isReplacementGuided`): the panel's prompt also says the replaced button can be added back from Add a Button, a tap on a button that can leave puts the new button in its place and selects it, and a tap anywhere else, outside the picture, on its blank parts, or on Settings or the microphone, leaves the request as it is, where an ordinary replacement would end; only Cancel or leaving the screen ends it. A layout from the other device does not end a guided request either: the request carries on in the new layout, selecting the button if the layout brought it, placing it if a space is empty, and otherwise still waiting. A guided visit shows no move hint
- `KeyboardToolbarPreview` draws the tray in the keyboard's backdrop with `KeyboardToolbarPreviewRow` over `KeyboardToolbarLetterRow`. The row draws each button as its real key (`KeyboardToolbarKeyFace`), the microphone in its chosen button style (`KeyboardToolbarMicrophoneFace`: Large Circle, Small Circle, or Square), and each empty space (`KeyboardToolbarEmptySpace`) in the columns `KeyboardToolbarRowGeometry` gives; the microphone is selected, moved, and dragged like any other button; a tap selects, a slide that starts sideways lifts a button as `KeyboardToolbarMagnifiedKey` (`KeyboardToolbarDragGesture`, a UIKit pan that begins only when the finger's first movement, read from its velocity, is more sideways than up or down, and that every other gesture the touch reaches waits on, the page's scrolling and the swipe back to the previous screen included, so a touch that starts on a button and moves up or down scrolls the page and neither moves under a lifted button); while a button is held, the others slide live to where letting go would put them, and every space keeps one outline view (`keyboardToolbarOutlineReveal`) that grows out from its middle or squeezes in toward it, in width only, as a button leaves or covers its space, so no outline ever appears or goes at once; a space a drag opens shows the dashed outline without a plus, a drop is turned into a `KeyboardToolbarDrop` (a start space, beside the row, or below the tray), and VoiceOver reads each space as one element with Move Left, Move Right, and, for a button that can leave, Remove from Toolbar actions
- everything drawn inside the tray takes its colors from `KeyboardToolbarLook`, which resolves the keyboard's own `KeyboardStyle` colors for the user's keyboard theme and the phone's light or dark appearance: the accent is the theme's `activeKeyForeground`, and the neutral is the keyboard's secondary label color. The keyboard's backdrop is drawn by the system and cannot be read, so the look stands in fixed dark and light backdrop colors for it. The app's screens are always dark, so `KeyboardPhoneAppearanceReader` reads the phone's own appearance from the screen when a picture appears and whenever the app becomes active again
- the letter row under the toolbar is the top row of the keyboard the user has: the letter layout chosen for the language the keyboard last typed in (`KeyVox.KeyboardActiveTypingLanguage`, resolved through `KeyboardTypingLanguageSelection`), read by `KeyboardBundledLetterLayouts` from the keyboard extension's copy of the typing data through `KeyVoxTypingLanguageCatalog.LetterKeyLayoutFile`, since the app does not bundle that data; `KeyboardToolbarPicture` gathers the look, the Vibes key's title, and that row for the views
- `KeyboardToolbarPanel` under the preview always describes the current state, its text always in full: the resting guidance (`KeyboardToolbarRestingGuide`: an arrows badge beside the line that any button drags, over what tapping a button does), the selected button from the catalog with its actions, a refusal's `InlineWarningRow`, the replace prompt with Cancel (a guided visit's own prompt when it asked), or what letting go of a button held below the tray would do. The selected button's actions are, when the microphone is selected, the Button Style card (`KeyboardToolbarMicrophoneStyleRow`: Large Circle, Small Circle, and Square side by side in left-to-right order, drawn as the real button with a white outline around the chosen one, dimming Large Circle with an `InlineWarningRow` when the toolbar has no empty space), then the Move row (`KeyboardToolbarMoveRow`: the Move label over the hint to tap the arrows or drag above, beside one pill joining yellow left and right arrow buttons, read by VoiceOver as Move Left and Move Right), then the full-width, red-tinted Remove button (`KeyboardToolbarRemoveButton`) for a button that can leave, or for Settings and the microphone a lock line, Settings' saying it doubles as the Cancel button
- the whole screen is one page that scrolls as a whole, the toolbar card included, so nothing on it is ever cut off, and its content starts as far below the navigation bar as the other settings pages' does (`AppScreenContentInset.tabPageTop`). Under the preview and panel are the word-suggestions note, only while Predictive Text is on, `KeyboardToolbarAddButtonCard`, and Reset to Default. The toolbar screen presents its own `KeyboardToolbarResetConfirmation` through the shared `deletionConfirmation` modifier.
- `KeyboardToolbarGallerySheet` is the Add a Button sheet, the one place a button is added: a system sheet with the screen behind it still taking touches. Its header, hint, search field (`KeyboardToolbarGallerySearchField`), and chips (`KeyboardToolbarGalleryChips`: All, New while a button is marked new, then one per group) stay put over the grid (`KeyboardToolbarGalleryGrid`, laid out by `KeyboardToolbarGalleryRows`), whose tiles (`KeyboardToolbarGalleryTile`) open `KeyboardToolbarGalleryDetails` under their row; `KeyboardToolbarGalleryTileName` lays out a tile's name, and `KeyboardToolbarGallerySearch` matches and orders the search's results
- a button from the gallery only ever goes into the highlighted empty space; only when no space is empty does Add to Toolbar start replacing, where the user taps the optional button the new one takes the place of. Because Auto-Capitalization, Auto-Correction, and Clips start off `KeyboardToolbarLayout.default`, replacing is reachable directly from a full default toolbar
- each time the screen is entered on an ordinary visit, the leftmost button nudges a little to the side and back to show that buttons move, except with Reduce Motion or VoiceOver on
- an app-local flag in the App Group defaults remembers that the user has removed a button once (`KeyVox.App.HasRemovedKeyboardToolbarButton`), which glows the freed space the first time only
- New markers: the update that adds a button lists it in `KeyboardToolbarNewButtons.addedInThisUpdate`, which is all its markers need; this update lists Clips. A listed button arrives off the toolbar, since an update never changes anyone's layout, and is new from that update until the end of the next visit to the Toolbar screen, only while it is off the toolbar. While one is new, a New badge (`KeyboardToolbarNewBadge`) marks the Toolbar card until the screen opens. When the screen appears, `KeyboardToolbarEditor.screenDidAppear()` marks the new buttons for that visit and saves every listed button as shown in the app-local `KeyVox.App.ShownNewKeyboardToolbarButtons` (raw values separated by spaces, kept on each device and never synced). During the visit the Add a Button card carries the badge, the gallery shows a New section first under All and a New chip after All, a new button shows both under New, where its details open, and in its own group, and its tile carries the badge and New as its VoiceOver value. A button that reaches the toolbar by any change loses its markers at once and never gets them back that visit, so Reset to Default cannot bring them back; leaving the screen clears them all
- `KeyboardToolbarMotion` gives the screen's animations, each a short cross-fade with Reduce Motion

### Local Rewrite Warmth Lifecycle

Prewarm is best-effort and utterance-scoped at the transformer contract level:

- after `AudioRecorder.startRecording()` succeeds, `TranscriptionManager` asks the style coordinator to prewarm for the selected style
- prewarm never blocks mic activation, URL handling, recorder startup, or audio capture
- `None` skips prewarm
- local rewrite prewarm prepares the selected style's base model and adapter without generating text
- successful prewarm consumes the cold-load duration so the following generation reports the model as cached
- after dictation output is published, `TranscriptionManager` releases the utterance-scoped Vibes lifecycle so the local rewrite model does not remain resident for the warm monitoring session
- stale, empty, unavailable-model, and cancelled utterance paths also release the same lifecycle
- model invalidation still explicitly unloads the local model cache
- repeated prewarm/release calls must remain harmless because `TranscriptionManager` owns the lifecycle hooks
- the Transcription AU extension follows the same utterance-scoped lifecycle through `TranscriptionAUSession`: prewarm when a dictation begins, release when it is published, cancelled, or abandoned
- a keyboard restyle loads the model on demand and releases it once its response is delivered, whether the rewrite succeeded, failed, or was cancelled, in the containing app and in the Transcription AU extension alike
- the end of a dictation or restyle leaves the model loaded while other such work still needs it; that work releases the model when it ends
- when the keyboard goes away, the Transcription AU extension releases the model at once through `StyleRewritePipelineCoordinator.releaseModel(reason:)`, without waiting for a cancelled restyle to finish

### KeyVox Vibes Instrumentation

Debug speed-profile output stays in the existing transcription log slot.
It reports:

- provider inference duration
- text transformation duration
- applied flag
- error summary when present
- style identifier
- processing mode such as `local-model`, `local-model-cleanup`, `local-model-cleanup+heuristic`, `local-model-cleanup-failed+heuristic`, `app-ipc`, or `heuristic`
- chunk count
- final inserted text when `KVX_DEBUG_LOG_RAW_TEXT=1`
- injection trigger duration and total end-to-end latency

`LocalStyleRewriteTextTransformer` also logs `[StyleRewriteLocal]` lines in debug builds with style, chunk, LoRA label, load duration or cached state, token counts, prefill/decode/total time, and decode tokens per second.

### iCloud Sync Rules

`CloudSyncCoordinator` syncs:

- dictionary payloads
- shared KeyVox installation history used to protect existing users from initial-entry seeding
- trigger binding timestamps
- auto paragraphs timestamps
- list formatting timestamps
- the shared page look (text size, theme, font, line spacing) and whether the Speak reader's dock shows, each with its own timestamp
- the keyboard toolbar's layout, with its timestamp

Restored dictionary timestamps count as local dictionary data only when a persisted local dictionary snapshot exists. Without one, a cloud dictionary payload is applied and persisted locally even when its entries already match memory, and a missing local dictionary file never overwrites existing cloud contents.

Each shared page look preset, and whether the Speak reader's dock shows, syncs on its own, as its raw value, the way a single setting does: a local change stamps its local modified date and is pushed, launch keeps whichever side changed last, and a newer change from another device is applied without being pushed back. `PageLookCloudSetting` names each preset's keys (`kvx.settings.speakReaderTextSize.v1`, `speakReaderTheme`, `speakReaderFont`, `speakReaderLineSpacing`, and `speakReaderDockVisibility`, each with a `…ModifiedAt` key), its `KeyVox.iCloud.SpeakReader…LastModifiedAt` local date key, and its default; the stored keys stay as they were when only the Speak reader existed. A local choice other than the default that has no saved date counts as changed now, so an existing choice is kept. A raw value this version does not know, such as a preset a newer version added, is applied as the default; a value that is not text is ignored. These keys are iOS only; the macOS app does not sync them.

The keyboard toolbar's layout (`AppSettingsStore.keyboardToolbarLayout`) syncs as a whole, the way a single setting does, as the text `KeyboardToolbarLayoutStorage` saves it, under `kvx.settings.keyboardToolbarLayout.v1` with `kvx.settings.keyboardToolbarLayoutModifiedAt.v1`, and `KeyVox.iCloud.KeyboardToolbarLayoutLastModifiedAt` holds the local date: a local change stamps its date and is pushed, launch keeps whichever side changed last, and a newer layout from another device is applied without being pushed back. A layout other than the default that has no saved date counts as changed now. A synced layout includes the microphone's button style; one that names a button this version does not know, such as one a newer version added, is applied with that button left out and its space empty, an unknown or omitted microphone style defaults to Large Circle, and the newer device's layout stays in iCloud as it was; a layout that breaks the rules is applied as the default layout. It is the only Keyboard setting that syncs, and these keys are iOS only.

`KeyVox` is created as an ordinary dictionary entry only when onboarding is incomplete and no local dictionary snapshot, synchronized dictionary payload, or shared installation history exists. Existing installations record shared installation history without changing their dictionaries. The entry remains user-owned after creation, so deleting it is synchronized normally and does not cause it to be recreated later.

`WeeklyWordStatsCloudSync` syncs only the current-week usage snapshot.

Weekly word stats merge by taking the maximum count seen for each device ID within the same week.

The Transcription AU extension records a dictation's words through its own `WeeklyWordStatsStore` on the shared defaults, under the same installation ID. A store adopts the persisted snapshot before it records, and the app adopts it on activation, so neither process overwrites the other's words.

Excluded from iCloud sync:

- Caps Lock latch
- keyboard haptics
- keyboard typing settings, layout settings other than the toolbar's layout, keyboard theme, Compact Keys state, and Split Keyboard state
- keyboard typing memory and its reset generation
- emoji Frequently Used ranking and chosen skin tones
- microphone preference
- KeyVox Vibes selected style
- KeyVox Vibes unlock cache
- KeyVox Vibes local trial state
- KeyVox Vibes intro/interacted state
- latest KeyVox Vibes utterance artifact
- onboarding state
- pending keyboard-tour handoff

## Share Extension Extraction Contract

The share extension is allowed to do best-effort extraction work before launching the containing app.

Current extraction order is:

1. selectable PDF extraction with rendered-page OCR fallback
2. web extraction for shared URL and HTML style payloads
3. directly shared text
4. OCR extraction for shared images

Rules:

- extraction should stop at the first non-empty useful result
- `KeyVoxShareOCRRenderingPolicy` owns OCR render width and tile geometry shared by image OCR and PDF page OCR; PDF fallback must render tiles through that policy instead of allocating whole-page bitmaps or inventing separate caps
- the share extension writes the shared `KeyVoxTTSRequest` payload through `KeyVoxShareBridge`
- the canonical playback-voice catalog for both the app and share extension lives in `KeyVoxPlaybackVoice`; the share extension must not depend on `AppSettingsStore`
- the share extension must not initialize the PocketTTS runtime or own playback state
- all actual playback still belongs to the containing app after `keyvoxios://tts/start`

## Live Activity Contract

The app owns Live Activity state; the widget renders it.

### App-Side Rules

`KeyVoxSessionLiveActivityCoordinator` mirrors:

- `isSessionActive`
- `sessionDisablePending`
- `liveActivitiesEnabled`
- combined weekly word count

The Live Activity should be shown only when:

- session is active
- session disable is not pending
- the user setting `liveActivitiesEnabled` is `true`

or while a background audio-recording intent's start is pending or the session that intent started is still active.

Turning the toggle off must end any active Live Activity immediately, except one an audio-recording intent requires, which ends with its session.

The coordinator reports a Live Activity as showing only while its activity state is active or stale; when the cached activity was dismissed or ended, it adopts another showing activity or requests a new one.

Background dictation intents require the coordinator to prepare or update the Live Activity before recorder startup. The coordinator keeps that preparation pending until startup resolves, then reconciles against the actual session state so a failed start cannot leave an orphaned activity.

When the app is terminated, `AppDelegate.applicationWillTerminate` asks the coordinator to end every showing Live Activity. The controller waits up to two seconds for the end requests because the process exits when termination handling returns. A process killed without that callback leaves the activity showing until the next launch, when reconciliation ends it because no session is active.

### Widget-Side Rules

`KeyVox_WidgetLiveActivity` owns:

- lock screen presentation
- Dynamic Island presentation
- stop button rendering

The widget stop action must use the shared `disableSession` Darwin notification through `EndSessionIntent`.

The widget is presentation-only:

- no session policy
- no state mutation beyond the stop action
- no app-owned business logic

## Keyboard Extension Contract

The extension is a transport and insertion surface, not the transcription owner.

`KeyboardViewController` should own only:

- UI event handling
- presentation lifecycle coordination
- toolbar mode switching
- full-access instructions presentation
- keyboard state transitions
- warm/cold app handoff
- mounting the microphone capture's web view for a dictation made in the keyboard
- keyboard-owned copied-text speak/replay transport presentation
- cancel flow
- host-text insertion
- cursor movement and key-repeat interactions
- page, keys-mode, and emoji-panel state
- letter-page typing coordination with the shared prediction session
- emoji page and emoji search coordination

### Keyboard Presentation Lifecycle Rules

Each keyboard controller builds its presentation tree when it appears and keeps it mounted until another keyboard is on screen after it left. Dismissal unbinds and hides the tree; it never removes it.

Rules:

- `KeyboardViewController` may be preloaded before the keyboard is actually shown, so it must **not** build the presentation tree in `viewDidLoad`
- the keyboard presentation tree is created only on the appearance path (`preparePresentationIfNeeded()`), once per controller unless it was released
- dismissal while the extension host is active (`viewWillDisappear` and `viewDidDisappear`) deactivates the presentation: it removes IPC observers, indicator callbacks, key-grid and suggestion-bar callbacks, the prediction bar callback, toolbar button targets, and emoji page and search bindings, and hides the presentation tree, popup overlay, and full-access overlay
- the presentation views must not be removed during dismissal: removing them there crashed inside Auto Layout
- UIKit can keep a dismissed keyboard's input view after releasing its controller, which leaves that controller's presentation views mounted and in memory; `KeyboardPresentationViewRegistry` records the views each controller mounts, and every appearance removes the ones whose controller has been released and that are off screen
- every view that stays mounted in the input view after dismissal must be registered with `KeyboardPresentationViewRegistry`
- the system runs every app's keyboard in one process and keeps the controller each app was left with for as long as that app is open in the background, yet makes a new controller when the user comes back; `KeyboardLeftBehindKeyboards` records each controller as it goes off screen, and once another keyboard is on screen, which can happen before the last one has gone, has them let go of their views, capture web view, predictions, and Transcription AU connection (`releasePresentation()`), so memory does not grow with the number of apps typed in; a released controller that does appear again is set up as a new one, and releasing one never clears a rescued dictation, which the keyboard on screen may be offering
- extension-host notifications reach every controller in the process; each acts only on those carrying its own extension context, so one app coming forward never sets up another app's hidden keyboard
- extension-host resign-active notifications must pause the active presentation without deactivating it so host app background/foreground does not blank the keyboard
- an extension-host resign-active notification also cancels a dictation the keyboard is still recording itself, which cannot continue in the background
- deactivating the presentation ends any dictation made in the keyboard and has the Transcription AU extension unload its models, so no model stays loaded for a dismissed keyboard
- nothing model-related loads in the keyboard's process; a dictation made in the keyboard adds only the web view and the Audio Unit host connection
- `deinit` does not remove the presentation views; it stops presentation updates, cancels the emoji delete repeat, and removes the host lifecycle observers
- the emoji search ends when the keyboard is about to disappear, as the system keyboard's does
- host lifecycle observers are controller-scoped and remain installed until the controller is released
- reactivation must preserve the same visuals, toolbar behavior, warning precedence, haptics, and insertion rules as a fresh keyboard presentation
- each appearance must resolve the opening page and Compact Keys mode from App Group defaults through `KeyboardOpeningLayout` before presentation setup; the persisted compact mode applies whenever the number page shows, so the extension returns to the user's persisted mode after a keyboard switch
- the controller must not read the focused field's document state until the host hands it over with the first `textDidChange(_:)` after appearing; reading earlier, even on a later main-thread turn, can reach freed host state
- each appearance and each extension-host activation adopts any typing-memory reset and rechecks installed models through `KeyboardInstalledModels`
- `AudioIndicatorDriver` attaches its update link to the logo bar view when presentation bindings activate and detaches it when they deactivate; frames come from the screen the keyboard is on and only while it shows, so host activity and keyboard appearance do not start or stop the indicator
- each UI update applies the saved keyboard theme as a `KeyboardThemeTrait` override on the controller, so a rebuilt presentation resolves the same theme

Implementation split:

- `KeyboardViewController.swift` owns the controller-facing event and state surface
- `KeyboardViewController+PresentationLifecycle.swift` owns presentation-tree creation, binding, teardown, and host-lifecycle observation
- `KeyboardLeftBehindKeyboards.swift` owns which off-screen controllers are still to let go of their presentation
- `KeyboardViewController+Debug.swift` owns debug-only lifecycle counters and testing hooks
- `KeyboardViewController+RescuedDictation.swift` owns offering a rescued dictation in the suggestion bar
- `KeyboardViewController+Split.swift` owns the split state the keyboard lays out in, and saving a split or join made with two fingers and playing its haptic
- `KeyboardViewController+Typing.swift` owns letter-page typing: field preparation, shift handling, word boundaries, picked-word spacing, suggestion taps, contested taps, held-delete word deletion, and the return to letters after symbols
- `KeyboardViewController+Emoji.swift` and `KeyboardViewController+EmojiSearch.swift` own emoji page and emoji search coordination
- `KeyboardTTSController.swift` owns keyboard-side copied-text speak transport state and the App Group request/start-stop coordination surface
- `KeyboardAppSettingsStore.swift` owns keyboard-side App Group settings persistence and notification dispatch for controls that mirror containing-app settings
- `KeyboardKeysMode.swift` owns full/compact resolution, visible row count, per-orientation, per-display, and Display Zoom key height, row spacing, top-row toolbar button height, and height selection
- `KeyboardDisplay.swift`, `KeyboardFoldableDisplay.swift`, and `KeyboardScreenShape.swift` resolve the display kind and landscape shape those sizes depend on
- `KeyboardDisplayZoom.swift` reads how much Display Zoom enlarges the keyboard, the factor the keyboard's height, key heights, row spacing, the toolbar's row and the padding around it, the logo bar's diameter, the toolbar buttons' icons, and the emoji page, search, and pickers shrink by so they take the same part of the screen as with Display Zoom off; on the iPhone 12 mini and 13 mini, whose screen shrinks its 375-point drawing to fit, the factor starts from the screen's pixels per point without Display Zoom rather than its drawing scale
- `KeyboardOpeningLayout.swift` owns the page and keys mode a field opens on
- `Input/KeyboardCompactKeysHoldController.swift` owns the cancellable activation timer for the `#+=` long press
- `DictationChange/` groups the latest untouched insertion long-press feature files
- `DictationChange/KeyboardDictationChangeController.swift` owns the artifact-scoped latest-insertion change facade, display-facing state, collaborators, and current session reference
- `DictationChange/KeyboardDictationChangeController+Actions.swift` owns long-press action entry points for Vibes, Paragraphs, Lists, and Caps Lock
- `DictationChange/KeyboardDictationChangeController+Session.swift` owns latest untouched insertion session construction from keyboard insertion results and app-published artifacts
- `DictationChange/KeyboardDictationChangeController+Variants.swift` owns deterministic state resolution, Vibes replacement lookup/generation, rendered variant caching, Caps display text handling, and shared preparation/debug helpers
- `DictationChange/KeyboardDictationChangeSession.swift` owns the latest-insertion session and rendered-variant value types
- `DictationChange/KeyboardDictationChangeArtifactStore.swift` owns lightweight App Group artifact reads for keyboard-side latest-insertion changes
- `KeyVoxCore.DictationDeterministicState` and `DictationDeterministicControlKind` are the shared paragraph/list state and action vocabulary used by iOS and macOS latest-insertion changes
- `KeyVoxCore.DictationDeterministicVariantResolver` owns target-state selection and saved-versus-rendered deterministic source selection
- `KeyVoxCore.DictationDeterministicTextFormatter` owns paragraph collapse, ordered-list line preservation, and post-rewrite layout adjustment
- keyboard `Core` is grouped by domain:
  - `Dictation/` owns recording-state handoff, generic startup-failure feedback, live indicator driving, and latest-insertion long-press changes
  - `Dictation/Standalone/` owns a dictation made without the containing app: `KeyboardStandaloneDictation` coordinates one dictation, `KeyboardMicrophoneCapture` with its page and scheme handler records, `KeyboardTranscriptionAUClient` exchanges messages with the Transcription AU extension on its own queue, `KeyboardTranscriptionAUConnection` hosts one of the extension's Audio Units, and `KeyboardTranscriptionAUConnectionPool` keeps those connections for the process; `KeyboardDictationController` sees them only through `KeyboardStandaloneDictating`
  - `Emoji/` owns emoji indexes, drawability checks, the shared emoji renderer, Frequently Used and skin-tone persistence, panel state, and emoji layout math
  - `Feedback/` owns extension-local haptics configuration and dispatch, including the Core Haptics text-input tap
  - `Input/` owns text insertion, key activation values, letter-case shift state, held-key popups, delete repeat and word deletion, symbol-page return, touch routing, special-key interaction, cursor trackpad behavior, and telling the two-finger split gesture from typing
  - `Prediction/` owns the keyboard adapters for the shared typing session: the prediction coordinator and engines, field typing traits, personal vocabulary building, and persisted typing memory
  - `Settings/` owns App Group-backed keyboard controls that mirror containing-app settings
  - `Split/` owns where the keyboard may split and where each row's keys lie joined and split
  - `Text/` owns casing and spacing heuristics for inserted text
  - `Theme/` owns the UIKit side of keyboard themes: the theme trait and palette-to-`UIColor` resolution
  - `Transport/` owns shared playback IPC plus non-visual keyboard transport state
  - Vibes-specific keyboard UI lives in the top-row button component, while latest-insertion long-press behavior lives with dictation because paragraph/list undo is not part of the Vibes entitlement boundary
  - cross-cutting layout, style, typography, and high-level keyboard state primitives stay at the `Core/` root
- `KeyboardLayoutGeometry.swift`, `KeyboardTopRowAccessoryLayout.swift`, and `KeyboardToolbarSlotPlan.swift` belong in `Core/`, not `Views/`, because they are shared layout math rather than renderable views

### Toolbar and Layout Rules

Toolbar modes resolved by `KeyboardToolbarMode.resolve` are:

- branded
- dictation-model warning
- dictation-model action warning
- full-access warning
- microphone warning

`hidden` remains a declared mode without warning text, but the resolver does not produce it. There is no update-required toolbar mode.

Within the branded toolbar, the full keyboard's letter page shows the suggestion bar in place of the Settings, Speak, Dictionary, Paragraphs, Lists, Caps Lock, Auto-Capitalization, Auto-Correction, and Vibes accessories while predictions are offered: the field allows predictions and shows suggestions, it holds letters, no latest dictation is still untouched, the emoji panel is closed, and no cancel control is showing. The dictation accessories show instead on the number and symbol pages, in Compact Keys, while dictating, transcribing, or playing speech, in a field without letters or predictions, and until the user changes the latest untouched dictation. While the emoji page or emoji search is open, the emoji search field takes the toolbar's place. The number pad shows no toolbar, as the system's number pad shows no bar: `KeyboardSymbolPage.showsToolbar` is false there, the root view moves the toolbar's row above the keyboard's top, out of sight, instead of hiding it in the stack, which would ask its fixed-height controls to fit a row of no height, and the keyboard is shorter by the row; while the emoji page or search is open over a number pad field, its field keeps the row's place and the keyboard its height (`KeyboardSymbolPage.keepsToolbarRow`).

#### Toolbar Layout

Which buttons the branded toolbar shows, and where, is the user's toolbar layout, edited in the containing app (see Toolbar Screen) and read by the keyboard each time it applies its state.

- the toolbar is ten equal spaces over the top row of keys, counted from the left, and every button, the microphone among them, takes one or two of them
- `KeyboardToolbarMicrophoneStyle` lists the microphone's three button styles: Large Circle (two spaces, the default), Small Circle (one space), and Square (one space); `KeyboardToolbarButton` lists the buttons in catalog order with how many spaces each takes for a given microphone style (Vibes two, the microphone one or two from its style, every other button one) and whether it is required (Settings and the microphone, which can move anywhere but never be removed)
- `KeyboardToolbarLayout` holds the space each button on the toolbar starts in and its `microphoneStyle` (defaulting to Large Circle); a button stays in exactly its space and spaces may be empty; every layout holds Settings and the microphone, keeps every button inside the ten spaces, and has no two buttons sharing a space; `KeyboardToolbarLayout.default` is Settings, Speak, Dictionary, Paragraphs, Lists, Caps Lock, Vibes, and the microphone in Large Circle, with every space full; Auto-Capitalization and Auto-Correction are optional one-space toggle buttons that start off the default layout, toggle their device-local typing settings on tap (with the same `KeyboardSettingsToggleButton` on/off look as Paragraphs and Lists and no press-and-hold action), and sync their toolbar positions with the layout like every other button; Clips is an optional one-space button that starts off the default layout too, opens the Clips drawer on a tap, and types the first tile on a press and hold (see Keyboard Clips Drawer Rules)
- `KeyboardToolbarLayout.isInRightHalf(space:)` says which half of the toolbar a space is in: the right half is the spaces from half the count on; the microphone's style change and the Clips drawer's wave go by it
- switching the microphone's style (`KeyboardToolbarLayout.settingMicrophoneStyle(_:)`) keeps every button in place when the width stays the same (Small Circle and Square); shrinking from Large Circle to a one-space style anchors the microphone to its nearer edge; switching to Large Circle slides the buttons between the microphone and the nearest empty space toward that space — choosing the side that moves the fewest buttons, breaking ties by the closer empty space and then the microphone's nearer edge, and keeping their order — and returns nil only when the toolbar has no empty space
- the starting layout (`KeyboardToolbarLayout.starting(isLeftHanded:)`), which a new install starts with and Reset restores, is the default layout, or its mirror image with the microphone at the left edge when the left-handed number pad (`KeyVox.LeftHandedKeyboardLayoutEnabled`) is on; after that the toolbar stays exactly as the user arranges it and is never mirrored
- `KeyboardToolbarLayout+Moves` owns where a button may move: a button moves into its target spaces and slides any buttons in the way toward the spaces it left, keeping their order and moving no other button further than the moving button's width; when the target ends partway across a two-space button on the far side, `dragStartSpace` holds whichever side of it the button is already shown on so drags never snap back or jitter, and `stepping` jumps across a two-space neighbor
- `KeyboardToolbarLayout+Placement` owns putting a button into a chosen empty space (a two-space button takes that space and the one to its right, or else the one to its left), removing an optional button, and putting a one-space button in another's place; none of them moves any other button
- `KeyboardToolbarLayoutStorage` owns how a layout is saved, in the App Group defaults under `KeyVox.KeyboardToolbarLayout` and in iCloud: one JSON object holding `startSpaces` (start spaces by button raw value) and `microphoneStyle`, with its keys in order; reading still accepts the earlier plain `startSpaces` dictionary and falls back to Large Circle for a missing or unknown microphone style, leaves out a button this version does not know so its space is empty, and gives the starting layout for the number pad's hand setting for nothing saved or a layout that breaks the rules
- the keyboard turns the layout into a `KeyboardToolbarSlotPlan`, the slot of each one-space accessory button, the two slots Vibes spans, the microphone's style and leading and trailing slots (equal for one-space styles), and the slot Settings and Cancel share, and `KeyboardTopRowAccessoryLayout` constrains each button over its slots: Large Circle stays centered across its two slots at its portrait or landscape diameter shrunk by Display Zoom, while Small Circle and Square match a single-key toolbar button's width and height over the microphone's one slot, and `KeyboardLogoBarView` draws either a circle or a key-cornered rounded square (with speaking progress sweeping clockwise from 12 o'clock on all three); `KeyboardRootView.apply` hides a button that is off the toolbar, so an empty space is drawn as nothing and takes no touches of its own
- a one-space button that is off the toolbar keeps its constraints over the Settings slot while hidden, so Caps Lock, which the other buttons level with in portrait, always has a place
- the suggestion bar spans the slots from the keyboard's edge to the microphone on whichever side of the microphone has more of them, the left side when both have as many
- the toolbar has never been customizable before, so nothing is migrated: with nothing saved the keyboard shows the starting layout, which is where the buttons always sat

While the keyboard is split (see Split Keyboard), the toolbar's ten slots follow a ten-key row's halves, five over each, so the toolbar splits between its fifth and sixth slots: in the default layout, right after Lists, and right before Lists in the left-handed starting layout (`KeyboardKeyGridView.layoutTopRowReferences`). Across those slots, Vibes stays two keys wide and extends into the gap from the half where the mic starts. The suggestion bar then stays beside the mic, on the side it takes when joined, and is 4.5 slots wide, the gaps between them included, so each of its three suggestions is as wide as one and a half of the split's slots; it reaches toward the empty middle rather than across it.

A suggestion word that fits its slot is centered by the slot's button. A word too long for its slot shows its end, as Apple's keyboard does, so the part not yet typed stays readable: `KeyboardSuggestionWordButton` moves its title so the word ends at the slot's trailing inset (`KeyboardSuggestionTitlePlacement`) and masks the title with a short gradient that fades the word's beginning out toward the slot's leading edge and hides what lies past it, with no ellipsis. Apple's bar cuts the word hard at its slot's edge and dims the letter the edge cuts through; KeyVox's slots are drawn as keys, so the fade ends the word inside its key instead. The mask is set only while a word is too long. VoiceOver still reads the whole word. The rescued dictation keeps its truncation at the end.

Speak shows with the other toolbar accessories whether or not a Speak voice is installed. Settings, Dictionary, and Speak stay disabled until the containing app reports onboarding complete. A Speak tap while no Speak voice is ready opens `keyvoxios://tts/setup`, which the containing app answers with the same KeyVox Speak help presentation as the Home help action; otherwise the tap goes to the keyboard's copied-text speak transport.

The keyboard root layout has an important invariant:

- the stable non-flashing keyboard structure lives in the main keyboard stack
- the warning UI is layered as an overlay on top of the toolbar row
- the warning must **not** be moved into the root arranged-subview layout path again
- `KeyboardRootView.apply` must invalidate layout when branded-toolbar Vibes visibility, the toolbar layout, or the hand setting changes so the measured accessory geometry is restored instead of retaining warning-mode spacing

That separation exists because putting the warning UI into the main root layout reintroduced the keyboard launch flash.

### Key Grid Layout Rules

Keyboard-specific row geometry must stay separated by responsibility:

- `KeyboardRootView` owns the stable keyboard shell, toolbar stacking, the top-row accessory button containers, the suggestion bar's placement, and the emoji page, search field, and results placement
- `KeyboardKeyGridView` owns page display and key interaction wiring; `KeyboardKeyGridPage` builds each page's rows once and keeps them, `KeyboardKeyFlipTransition` turns one page's keys over into another's when the typing language changes, and the keys into their new places when the keyboard splits or joins, on the timing `KeyboardKeyFlipWave` gives each key, `KeyboardKeyGridView+Touches.swift` owns multi-finger touch handling, `KeyboardKeyGridView+Split.swift` and `KeyboardKeyGridView+SplitFlip.swift` own the split keyboard on the key grid and its flip, and `KeyboardKeyGridView+Swipe.swift` owns following a finger through the swipe gate and handing on its path, with `KeyboardSwipeTrailView` drawing its trail
- `KeyboardSymbolLayout` owns which keys each letter, number, and symbol page (the letter rows from `KeyboardLetterRows`), Compact Keys, the emoji search row, and the globe row contain, taking a field's bottom row from `KeyboardFieldBottomRowKeys` and the number pad's rows from `KeyboardNumberPadLayout`
- `KeyboardLayoutGeometry` owns live measurement-based row sizing, `KeyboardToolbarSlotPlan` owns which top-row slots each toolbar button takes for the user's toolbar layout, and `KeyboardTopRowAccessoryLayout` owns accessory alignment rules
- `Core/Split/` owns the split keyboard's geometry: `KeyboardSplitState` decides where the keyboard splits, `KeyboardSplitRowPlan` where one row's keys lie joined and split from `KeyboardSplitGeometry` and `KeyboardSplitBottomRowGeometry`, and `KeyboardLayoutGeometry.SplitRowLayout` lays the row out from its plan

Do not push special-case row width math back into `KeyboardSymbolLayout` when the requirement depends on the rendered keyboard width.

Current key grid layout rules:

- in full mode the first row's keys stay equal-width on every page, and the number and symbol pages keep their second row equal-width too
- the letter page's letter rows come from the typing language's letter layout (`KeyboardLetterRows`), the rows of Apple's iOS 27.2 iPhone keyboard for that layout with every width in letter keys: a letter key is as wide as the key grid split among the layout's width in letter keys (ten for QWERTY, eleven for QWERTZ-German), less the gap between keys, and every other key, inset, and gap is that many letter keys wide, gaps included, so each letter sits where Apple's keyboard draws it scaled to the key grid; shift and delete are as wide as Apple's, with Apple's padding left as a gap between them and the letters, except in a layout whose file says they fill that padding (`shiftAndDeleteFillPadding`, set only in QWERTY), where they take it in and reach the row's letters, so QWERTY's span 1.5 top-row keys as they always have; other padding insets the row from its edge, as the QWERTY middle row's half-key inset; a row of equal keys filling the row, such as QWERTY's top row, stays equal-width without `KeyboardLayoutGeometry`
- the number and symbol pages' delete row uses 1.5-key side keys, with the middle keys evenly dividing the remaining width, in both full and Compact Keys modes
- the key widths `KeyboardLayoutGeometry` sets stay one priority below required: they are worked out from the key grid's width only for the page showing when the grid lays out, so after the grid resizes (each new keyboard sizing up from the system's placeholder size, rotation, folding) they do not fit the row until that page lays out again, which for a hidden page is the next time it shows; at required priority Auto Layout broke key constraints to resolve that, which could leave the keyboard's layout engine unable to remove those keys later and crash the cleanup in `KeyboardPresentationViewRegistry`
- for the same reason, the key grid's height in `KeyboardRootView` stays one priority below required, since it follows the keyboard's shape only once the keyboard lays out and would otherwise squeeze the toolbar while the keyboard sizes up, and a key popup's title insets stay one priority below required, since the popup lays out before it is first sized; every shown popup is sized to fit its insets
- bottom-row side keys use a 2.5-key span in portrait and a 2-key span in landscape; the page key and the emoji key share the leading side key's width, and the space bar consumes the remaining width
- without the emoji key, the page key takes the full side-key width; the emoji search's bottom row is the page key, space, and done
- whenever the system asks the keyboard for its own globe key, on any device, the bottom row adds the globe after the page key and narrows the emoji key to one top-row key; the globe's touches go to the system input-mode list
- keys are shorter in landscape in both full and Compact Keys modes; landscape means the keyboard's scene is wider than it is tall, not the interface orientation
- on an open foldable's inner display, detected as a display regular in both width and height without the pad idiom, landscape keys are taller and key rows sit further apart than on other iPhones
- on a full-width iPad keyboard, keys are taller than on iPhone in both orientations, and in landscape the top-row toolbar buttons stay shorter than the keys; an iPad's floating keyboard uses the iPhone sizes
- touches in the gaps between keys, and in the keyboard's outer padding, type the nearest key
- characters type when their finger lifts, or as soon as another finger lands, so overlapping taps type in the order they landed; where the keyboard may split, a second finger that may be starting the split gesture holds the first finger's character back instead (see Split Keyboard)
- on the inner display of an open foldable in landscape the keyboard splits into two halves (see Split Keyboard)
- keys in the key grid draw no per-key blur and give their shadows an explicit rounded path, so no key is redrawn or has its shadow worked out from its contents every frame; toolbar keys draw no blur either and tint the keyboard backdrop like the other keys
- the Settings slot is derived from the live geometry of the top-row key the toolbar layout puts Settings over (`1` in the default layout) and swaps statically between Settings and Cancel
- in the default toolbar layout, top-row Speak aligns over `2`, Dictionary aligns over `3`, Paragraphs aligns over `4`, Lists aligns over `5`, Caps Lock aligns over `6`, the Vibes selector spans `7` and `8`, and the logo bar sits over the far-right `9`/`0` area; a customized layout follows the toolbar rules above
- with the Vibes feature unavailable, or Vibes off the toolbar, the Vibes key is hidden and every other top-row accessory keeps its own space
- with Vibes available but Vibes AI not installed, the Vibes key stays visible and taps route to the app-owned, access-aware model-recovery flow instead of cycling styles
- the left-handed number pad setting moves only the split number pad; it never mirrors the toolbar or changes typed symbol order
- a top-row accessory sits over exactly the slots the toolbar layout gives it, and a space the layout leaves empty stays empty
- top-row accessory buttons use normal key palette/pressed outline behavior unless their dedicated component intentionally says otherwise
- keyboard settings toggles should indicate setting state without looking permanently pressed

Compact Keys rules:

- feature availability defaults on, but the keyboard itself defaults to full mode
- a half-second long press on the primary-page `#+=` key activates compact mode and emits the same success-style interaction haptic used by keyboard long-press actions
- compact mode omits the first two symbol rows and keeps the final punctuation/action row plus the bottom row
- the compact row's leading key becomes the `keyboard` SF Symbol and restores the full keyboard with one tap and a medium interaction haptic
- normal `#+=` behavior remains unchanged when the hold does not activate or the feature is unavailable
- the hold does not activate while the emoji search is open
- Compact Keys applies only to the number and symbol pages: ABC from Compact Keys shows the full letter keys without clearing the persisted compact-active flag, and 123 from the letter page returns to Compact Keys when that flag is set
- both modes must use explicit controller-view heights, one priority below required so the system's placeholder size while a new keyboard sizes up does not force Auto Layout to break a constraint, taken from the portrait heights for full and compact (`KeyboardStyle.fullKeyboardHeight` and `compactKeyboardHeight`), changed by however much shorter or taller the key grid is in landscape, on an open foldable, or on iPad, and shorter by `KeyboardStyle.toolbarRowHeight` on the number pad, which shows no toolbar, unless the emoji page or search is open there; under Display Zoom the height around the keys and the key grid each shrink by the zoom's size scale, so the keyboard takes the same part of the screen as with Display Zoom off
- while the emoji page or emoji search is open the keyboard lays out in full mode, Compact Keys staying the user's mode underneath, and the emoji search adds `KeyboardEmojiSearchGeometry.addedKeyboardHeight(sizeScale:)`, shrunk by the Display Zoom, to the controller-view height
- `KeyboardStyle` owns those height constants; do not infer either height from transient host bounds
- `KeyboardKeysMode` owns visible row count, per-orientation, per-display, and Display Zoom key height, row spacing, and derived key-grid height, while `KeyboardSymbolLayout` owns which rows and restore key appear
- active mode is persisted separately from availability and survives keyboard-extension recreation
- disabling availability forces full mode and clears the persisted compact-active flag

iOS may briefly display a host-cached frame while recreating a third-party keyboard at a different height. The extension must still establish the resolved mode and explicit height before presentation setup; it cannot control the host's cached transition frame.

The important implementation detail is that these widths are measured from the live top-row grid, so portrait and landscape share the same ratios, apart from the bottom row's narrower landscape side keys, without mixing keyboard shell concerns into the symbol model layer.

### Split Keyboard

On the inner display of an open foldable iPhone in landscape the keyboard splits into two halves, one under each thumb, as Apple's keyboard does there.

Where it splits (`KeyboardSplitState`):

- only where `KeyboardDisplay` is an open foldable's inner display and the keyboard is landscape, partially or fully open alike, and only while the Split Keyboard setting is on (`KeyVox.SplitKeyboardEnabled`); there the keyboard is split until the user pinches it together and stays as the user last left it, across fields and apps (`KeyVox.SplitKeyboardActive`)
- folded, upright on the inner display, and on every other display the keyboard never splits; the emoji page and the emoji search never split either (`KeyboardSplitState.showing(emojiPanel:)`), as Apple's emoji keyboard does not
- a change of split state that does not come from the two-finger gesture, such as rotating, folding, or the setting, shows at once without the flip

Layout:

- a page shown where the keyboard may split is built to split (`KeyboardKeyGridPage.Layout.canSplit`): every row but the number pad's is laid out by its `KeyboardSplitRowPlan`, joined exactly as on a page that never splits, and split by `KeyboardSplitGeometry`; the letter rows split from the layout's own items (`KeyboardLetterRows.Row.splitItems`), each key at its own width and its padding empty, even in a layout whose shift and delete fill that padding while joined
- the halves keep the full keyboard's outer edges; a row laid out in units (letter keys for a letter row, ten units for the number and symbol pages' rows) keeps its units, and a unit narrows so both halves together are as wide as the keys' span less the empty middle; a key left of the row's middle goes to the left half and is placed from the left edge, a key right of it goes to the right half and is placed from the right edge, and a key centered exactly on the middle shows in both halves
- the number and symbol pages' third row, in Compact Keys too, is a ten-unit row: the page key and delete 1.3 units each, 0.2 units of empty space inside each, and each character 1.4 units
- the system's split is drawn scaled to the key grid, as its full layouts are (`KeyboardSplitGeometry.scale`), with the keyboard's own gap between keys
- a key shown in both halves has a second key view, hidden while joined, lying on the key it copies until the keyboard splits and never hit by touches while hidden; a tap on the second copy reaches typing as the same tap on the first, and letter frames are reported once, where the first copy lies (`KeyboardKeyGridView.typedPlace`)
- the bottom row (`KeyboardSplitBottomRowGeometry`): the left half holds the page key, the globe, and the emoji key, then a space bar; the right half holds a second space bar and the field's keys and ends in return: return alone in a default field, the dot and return in a web search field, the at sign, the dot, and return in an email field, and the at sign and hash sign with no return in a Twitter field; a web address field has no space bar, and its dot, slash, and web ending share the space bars' place in equal thirds, the dot in the left half; the system's right half also holds a dictation key, which the keyboard has not, so that place goes to the right space bar, and a globe or emoji key the row lacks gives its place to the left space bar, or to the dot in a web address field
- the number pad does not split: it is as wide as the system's split number pad, scaled to the key grid, at the grid's right edge, as the system's sits, or at its left edge with the left-handed number pad on
- the language code shows on the right half's space bar, and either space bar starts the cursor trackpad
- swipe typing is off while split (see Swipe Typing Rules)
- the toolbar and suggestion bar split as Toolbar and Layout Rules describe

The gesture (`KeyboardSplitGestureDetector`, distances in key pitches, a pitch being a tenth of the key grid's width):

- two fingers spreading apart split the keyboard and two pinching together join it; a spread while split or a pinch while joined changes nothing
- two fingers are watched from the moment the second lands, only when it lands within 0.3 seconds of the first, not on delete, which deletes as it lands, and no swipe, cursor trackpad, or held key's popup is under way; they make the gesture once both have moved sideways, more sideways than up or down, in opposite directions, each at least 0.3 pitches, and the space between them has grown or shrunk by at least 0.9 pitches, which two thumbs typing over each other never travel
- a third finger, a finger lifting, a held key's popup opening, or Compact Keys opening from a held `#+=` ends the watch, and so does the cursor trackpad, at the first move after it starts; after the gesture nothing is watched until every finger has lifted
- well before they make the gesture, the two watched fingers have started it: both have moved sideways, more sideways than up or down, in opposite directions, each at least 0.1 pitches, a third of what the gesture takes; from then until the watch ends the keys under them show no bubble and open no held key's popup, so only the keys show as the fingers move, while the keys still look pressed and still type as usual if the fingers turn out to be typing; a bubble still shows the moment a finger lands, as for any tap, since fast two-thumb typing lands its fingers as close together as the gesture does
- a split or join made with the gesture plays the light interaction haptic a change of typing language plays, through the same `KeyboardInteractionHaptics`, as the keys start to flip, and none with Keyboard Haptics off; a gesture that changes nothing plays none
- while two fingers are watched, the character the second finger's landing would type for the first is held back, and typed, in the order the fingers landed, as soon as either finger lifts, another lands, or the watch ends; a held key's popup about to open or Compact Keys about to open end the watch first, so the held-back character goes in before them, and the key offers what it shows after that character, lowercase after a letter that used up the shift at the start of a sentence; once the fingers make the gesture the held-back character is dropped, and every key they held lets go at once, typing, repeating, opening, or steering nothing and no longer looking pressed, with every bubble and held key's popup gone; the globe's touch stays with the system, its key no longer looking pressed

The flip (`KeyboardKeyGridView+SplitFlip`, built on the language switch's key flip):

- the keys, the toolbar's buttons, and the suggestion bar of each half follow that half's finger: a wave starts where the finger began and spreads both ways along the way it moved, the nearest keys turning first (`KeyboardKeyFlipWave.Sweep`), and each key turns about the line across that way, so its face turns the way the finger moved
- each key travels to its new place as it turns and takes its new width while edge-on, so it is never drawn stretched; the second copy of a key shown in both halves turns in as the halves part and away as they close
- the wave's timing is `KeyboardKeyFlipWave.split`, a little slower than the language switch since the keys travel; a flip that starts while one still plays carries on from how the keys show at that moment
- with Reduce Motion nothing moves: the keys fade out where they lie, the keyboard shows empty while they take their new places, and they fade in there (`KeyboardKeyFlipWave.splitFadeThrough`), so the old layout and the new never show together

The split matches Apple's split keyboard on the iPhone Duo's inner display: `KeyboardSplitGeometry.Measured` and `KeyboardSplitBottomRowGeometry.Measured` hold Apple's spans, gaps, and pitches, and `KeyboardSplitMeasuredFrames` holds the key frames the tests check against:

- splitting never changes the keyboard's frame, its row tops, or its key heights; only the keys' left edges and widths change
- a key shown in both halves sits in the middle gap against the left half
- the number pad is one three-column pad on the right half, with nothing on the left
- the emoji keyboard does not split; the suggestion bar's candidates sit over the right half alone
- Apple's keyboard switches between Full and Split from a menu at the left end of its suggestion bar; Settings has no switch for it

### Warning Toolbar Rules

The branded toolbar requires:

- installed model
- `hasFullAccess == true`
- microphone permission granted

When the active provider's dictation model is not installed, or its artifacts need repair:

- keep the key grid visible
- hide the branded toolbar controls
- show the warning toolbar with the install message, or with the repair message `KeyboardDictationModelStatus` resolved

When the model is installed but Full Access is missing:

- keep the key grid visible
- hide the branded toolbar controls
- show the red warning toolbar
- allow the user to open the full-screen `FullAccessView`

When the model is installed and Full Access is granted but microphone permission is missing:

- keep the key grid visible
- hide the branded toolbar controls
- show the red warning toolbar with the microphone message
- do not show the Full Access instructional button

When a microphone tap cannot start dictation:

- keep the branded toolbar and key grid visible
- the keyboard does not inspect its own audio session or other apps' audio before a tap; a tap either hands off to the containing app through the warm or cold path or starts a dictation made in the keyboard, so audio another app holds never blocks the request on the keyboard side
- when `AudioRecorder.startRecording()` throws, have the containing app publish the separate `recordingStartFailed` state through the existing App Group bridge
- a dictation made in the keyboard shows the same failure when a call holds the microphone or it does not start in time; any other way it fails to start hands it to the containing app, which shows the failure if its own start throws
- do not use CallKit or represent the failure as phone-call detection
- replace the microphone with a red X for two seconds
- use the same generic failure feedback for that explicit startup failure or a keyboard-side no-response timeout
- return to the microphone with the logo control's existing animated transition; a state that moves on straight to recording or transcribing reapplies its indicator phase so the bars do not stay idle

Warning precedence must remain:

1. dictation model not installed -> dictation-model warning
2. dictation model needs repair -> dictation-model action warning
3. Full Access missing -> full-access warning
4. microphone permission missing -> microphone warning
5. otherwise -> branded toolbar

A required app update is not part of this precedence; the keyboard keeps dictation available while the containing app shows its forced-update prompt.

Installed-model availability comes from `KeyboardInstalledModels`, checked when the keyboard appears and when the extension host becomes active, and reused for every toolbar update in between because models are added or removed only in the containing app.

`FullAccessView` is keyboard-only instructional UI. It does not route through onboarding state or the containing app.

### Letter Typing and Prediction Rules

Typing languages:

- each typing language is one folder in the package's `PredictiveData`, named by its identifier (`en`), holding its dictionary, context model, rankers, accent overlay, word lists, held-key characters, spacing character lists, and swipe vocabulary (words people write that the dictionary lacks, and words of swipe.futo.org's training sentences it lacks, which the swipe lexicon is built from beside the dictionary), plus a `language.json` with the rules that differ between languages: the letter layout the keyboard shows and the alternatives Apple's keyboard offers for the language in Apple's order (English: QWERTY, then AZERTY, QWERTZ, and Dvorak), the letters single-letter edits try, the vowels a short typed word needs, the words always written with capitals, and the quotation marks, with the space the quote key types inside double marks where the language has one (French: a no-break space, `« ` and ` »`, as Apple's French keyboard types them)
- a regional variant, such as Latin American Spanish's `es-419`, is a folder of its own with its own `language.json`, held-key characters, and spacing character lists, and names in `language.json` the folder whose data it uses (`sharedDataFolder`, such as `es`): its dictionary, context model, rankers, accent overlay, word lists, and swipe files come from its own folder where it has them and from that folder otherwise (`TypingLanguageResources`), so it bundles only the data measurement shows it needs of its own; its words spelled with capitals are those of the folder its dictionary comes from, and it keeps its own learned words and typing memory, under its own identifier
- French (Canada) (`fr-CA`) is a regional variant too: Apple's QWERTY-Accents first, then QWERTY, AZERTY, and QWERTZ, naming `fr` in `sharedDataFolder`, so it types with France's dictionary and models, which type Canadian French as accurately as France's (`Tools/KeyVoxTypingModels/README.md`); a word picked from the bar loses its space before `- / : ; ? !`, where France keeps it, and its `webEndingsLocale`, `fr_CA`, offers `.ca` where France's `fr_FR` offers `.fr`, as Apple's French (Canada) keyboard does
- a language's swipe model is its `swipe.json`, encoder, and swipe lexicon; a language without them (`TypingLanguage.offersSwipeTyping`) is typed by tapping alone. English, German, French, and Spanish bundle one; a regional variant, such as `es-419` or `fr-CA`, swipes with its shared folder's unless it has its own
- a swipe model's letters (`letters` in `swipe.json`) are the letters its language's default layout gives keys of their own: German's include "ä", "ö", and "ü", Spanish's "ñ"; a word's swipe form keeps those letters' accents and folds every other accent onto its base letter, and writes a letter no key types that `spelledLetters` names as the letters people swipe for it, French "œ" as "oe" (`SwipeLetterForm.form(of:letters:)`, `SwipeModelSettings.formLetters`); on one of the language's other layouts without a key for one of those letters, such as German's QWERTZ, the letter is swiped on its base letter's key, scored as that key (`SwipeKeys`), so "für" is swiped over "u" there
- a language's text rules (`TypingLanguage.textRules`, `TypingTextRules`) come from its `language.json` too, and the typing session reads the text around the cursor by them: the mark its apostrophe key types after a letter, its closing single quotation mark, belongs inside words as an apostrophe does (German "‘": Apple's German keyboard types "Geht‘s"), and the words before the cursor are looked up with their apostrophes straight, as the dictionary writes them, while a word the keyboard learns keeps the typographic apostrophe in place of the language's mark, and with `ordinalPeriods` a period right after a digit writes an ordinal number and ends no sentence (Apple's German keyboard leaves shift off and suggests lowercase words after "Am 3. "), and its `sentenceOpeningMarks` (Spanish "¿" and "¡"; none when absent) open a sentence before its first word: typed where a sentence starts, the sentence still starts after them, and typed inside a sentence, it goes on; `TypingLanguage.startsSentence(after:)` reads sentence starts by them
- a language's `language.json` also names the locale of Apple's keyboard for it (`webEndingsLocale`), whose web endings the keyboard adds to the device region's (see Field Keys), and, where the language's keyboard writes the apostrophe of the words it writes as another mark, that mark (`writtenApostrophe`): corrections, suggestions, revisions, next words, and swiped words take it, as Apple's German keyboard writes a restored "geht’s" with "’" while its apostrophe key types "‘", and a word typed with an apostrophe keeps the one typed
- Spanish (`es`) is a folder beside English's, following Apple's Spanish (Spain) keyboard: the QWERTY-Spanish layout, then QWERTY, AZERTY, and QWERTZ; “ ” and ‘ ’ quotes; Apple's Spanish long-press popups, ordinals on the digits included; no words always written with capitals; and English's spacing character lists but where Apple's Spanish keyboard spaces punctuation otherwise: a word picked from the bar keeps its space before an apostrophe, and the bar offers no next words right after ":". Its language data (context model, sentence openers, word followers, unknown-word followers, grammar words, and `capitalized_spellings_es.txt` in `KeyVoxLinguistics`) and its typing models (dictionary, correction and completion rankers, autocorrect decision model, and an empty accent overlay, as LatinIME finds its accented words from their plain letters) are bundled, built from counts that take its written sources 20 times and a larger context model (`Tools/KeyVoxLanguageModel/README.md`, "Context model"); right after a sentence opening mark where a sentence starts, the suggestion bar offers the language's openers after that mark (`PredictionRequest.sentenceOpeningMark`, `opening` lines of `sentence_openers.txt`), Spanish's question words after "¿" as on Apple's keyboard; a letter with a key of its own on the layout, such as Spanish "ñ", is aimed at that key, and any other accented letter at its plain letter's key (`TouchAlignmentScorer`)
- Latin American Spanish (`es-419`) is a regional variant of Spanish, following Apple's Spanish (Latin America) keyboard (Apple's data gives `es_419` a keyboard of its own, which most Latin American regions use): its folder holds its own `language.json` (Spanish's layouts, letters, quotes, and opening marks), held-key characters, and spacing character lists, and names `es` in `sharedDataFolder`, so it types with Spain Spanish's dictionary, context model, rankers, word lists, sentence openers, and capitalized spellings. Its rules follow Apple's Latin American keyboard: no `l·l` popup on "l"; `es_419` as its `webEndingsLocale`, whose web ending `.gob` joins the region's, as on Apple's Latin American keyboard; and Spain Spanish's spacing character lists, as Apple's two Spanish keyboards space punctuation alike. Like Apple's Latin American keyboard, it leaves a name such as "maria" as typed, as Spain Spanish already does. Spain's data is shared because, measured on WildChat sentences typed in Latin America, it fixes mistyped words as well as on sentences typed in Spain, and every build that counted Latin American text more restored fewer accents on Spain's held-out sentences and Apple's 45 (`Tools/KeyVoxLanguageModel/README.md`, "Latin American Spanish")
- each of Apple's letter layouts is one file in `PredictiveData/letter_layouts`, named by Apple's layout name, holding the letter rows of Apple's iOS 27.2 iPhone keyboard (the `Dynamic-<layout>-Small` rows the phone draws scaled to the keyboard's width): each row's character keys, shift and delete keys, and padding, with their widths in letter keys, every row equally wide, and whether a keyboard draws shift and delete across the padding beside them (`shiftAndDeleteFillPadding`, only QWERTY, which keeps English's keyboard as it was) or at Apple's widths beside Apple's gap; `LetterKeyLayout.bundled(identifier:)` reads one, and the engine aims touches at its letters before the keyboard reports its key frames while the keyboard draws its rows from the same layout
- `TypingLanguageCatalog` (the package's `KeyVoxTypingLanguageCatalog` product) lists the folders that have a `language.json` and the layouts each offers, reading only that file, so no language list is written anywhere else; `TypingLanguageCatalog.bundled()` reads the package's own copy
- `TypingLanguage.bundled(identifier:)` reads one folder; `PredictiveEngine`, `PredictiveTypingSession`, `HeldKeyCharacters`, and `CharacterList` all take the language, so the rules that differ between languages come from it, while rules the bundled languages share, such as which marks end a sentence, stay in the shared code
- the words a language spells only with capitals come from `KeyVoxLinguistics`, which bundles one list per language (`capitalized_spellings_<language>.txt`) shared with dictation
- the keyboard types in `KeyboardTypingLanguage.current`, whose files are compiled into the package: one of the languages the user selected in the KeyVox app (`KeyboardTypingLanguageSelection`), loaded in the layout chosen for it (`TypingLanguage.bundled(identifier:letterLayout:)`, which refuses a layout the language does not offer); the keyboard opens in the language it last typed in (`KeyVox.KeyboardActiveTypingLanguage`), or in the first selected one when that one is no longer selected, and rereads the user's languages each time it appears and its host becomes active
- a change of language or layout goes through `KeyboardViewController.applyTypingLanguage()`, the one place it reaches the keyboard: the swipe being decoded is dropped, the letter page shows in the new layout (only the letter pages of the layout showing are kept, the emoji search's included: those of the layout before are let go once the key flip ends, or at once without one, so the keyboard holds one layout's keys however many languages it has shown, and the other pages are the same in every layout), the keys on screen turning over into it (the key flip, below), its key frames are reported again, the typing session starts over in the new language, learning into that language's memory, whose learned words replace the previous language's in suggestions and swipes, both prediction engines let go of the previous language's files, loading the new one's when next needed, with the user's vocabulary carried over, and held-key characters, word-ending characters, and quotation marks follow the new language; only the active language's dictionary, models, and swipe model are ever loaded; the other selected languages' dictionaries are opened alone, without their models, only while the user's known names are checked against them (below), and let go at once
- with more than one language selected (`KeyboardTypingLanguageSelection.switchesLanguages`), a swipe across the space bar, from one end toward the other, switches to the next selected language (right) or the previous one (left), wrapping around at either end, in place of typing a space (`KeyboardSpaceLanguageSlide`): the finger must go sideways at least half the space bar's own width (`minimumTravelShare`), more sideways than up or down; a shorter slide, or a hold followed by a small move, types a space as a tap does, however long the finger stayed down; a finger held still until the trackpad starts moves the cursor and never switches, and with one language, or in the emoji search, the space bar works as before
- a switch saves the new language as the last used, plays a light haptic, goes through `applyTypingLanguage()` with the key flip's wave going the way the finger swiped, and the space bar's short code follows it; while the keyboard has more than one language, the code of the language it types in stays at the space bar's bottom right on every page, as on Apple's keyboard (`KeyboardLanguageCodeLabel`), and none shows with one language: the language code in capitals, such as `EN`, with the region added, such as `FR CA`, only when two selected languages share a code and the region is a single country, so Latin American Spanish (`419`, a region of several countries) shows `ES` beside Spain's `ES`, as Apple's keyboards do (`KeyboardTypingLanguageName.shortCode`); VoiceOver reads the language's full name as the space bar's value while the code shows
- the key flip: a change of language or layout while the keys are on screen turns every key of the key grid over, the letter keys and shift, delete, the page key, emoji, globe, space, and return alike, on whichever page is showing, while the toolbar's keys stay still (`KeyboardKeyFlipTransition`). A wave crosses the keys (`KeyboardKeyFlipWave`), left to right, or right to left after a swipe to the left, lower rows a little after the rows above; each key turns away about its middle until it is edge-on, and the key of the new layout turns in from edge-on where the wave has passed, so rows of different key counts and widths rearrange while their keys are edge-on. The new page is the one showing from the start and only the keys' layers are animated on top of where the keys lie, so a tap during the flip lands on the new layout; the leaving page stays visible only until the flip ends, when the leaving layout's pages are let go, and any other page change ends the flip at once. Nothing is drawn off screen or kept, so the flip adds no lasting memory, and it turns the keys as each theme draws them. With Reduce Motion the keys of the two pages crossfade instead, and a change that keeps the same page shows no animation. A keyboard that is not on screen changes without any animation. The same flip shows the keyboard splitting and joining, with its own pace, a wave in each half that follows that half's finger, and its own Reduce Motion fade (see Split Keyboard); the language switch's wave, pace, top-over-bottom turn, and crossfade are unchanged by it. Opening and closing Clips uses this transition on the keys. A separate instance turns the visible results in both drawers on a filter change (see Keyboard Clips Drawer Rules)
- the system's globe key is never repurposed and the keyboard adds no globe key of its own for languages
- the folders are found through `KeyVoxPredictiveKeyboardResources`, which a host outside an app bundle, such as the Android engine, configures with the package's unchanged resource bundle, as it does for Core and `KeyVoxLinguistics`

`KeyVoxPredictiveKeyboard.PredictiveTypingSession` is the typing source of truth for the letter page. The keyboard reports taps, and text changes with the text on both sides of the cursor, asks the session what space, return, a word-ending character, a character after a suggestion tap, or a suggestion tap should change, and applies the returned `TextEdit` through `KeyboardTextInputController`. The keyboard must not re-implement correction, completion, next-word, sentence-opener, personal-word casing, or undo rules locally.

Field preparation:

- after appearing, the keyboard waits for the host's first `textDidChange(_:)` before reading the field; until then it opens as the Open on 123 setting says
- `KeyboardTypingTraits` resolves what the field allows from its keyboard type, content type, secure entry, autocorrection type, and autocapitalization type, then narrows it by the shared keyboard typing settings; a feature the field turns off stays off whatever the settings say, and swipe typing stays off in a typing language without a swipe model
- numeric-only keyboard types, secure entry, and password content types turn predictions off; email, URL, and username fields keep predictions but not autocorrection
- a web address or email keyboard type whose field turns autocorrection off turns predictions off too, as Apple's keyboard drops its suggestion bar there; the toolbar accessories show in the bar's place
- a number pad, ASCII number pad, or decimal pad field opens the full-size number pad whatever the Compact Keys and Open on 123 settings say, and keeps it, as the pad has no page keys; on the full-width iPad keyboard, which shows no number pad, it opens the number page in the user's Compact Keys mode, as a numbers-and-punctuation field does
- a numbers-and-punctuation field or the Open on 123 setting opens the number page, which stays until the user taps ABC; after that, symbols return to the letters again
- `KeyboardTypingTraits` carries the field's `KeyboardFieldKeys`, so a field asking for other keys also counts as a change of fields
- a change of the field's typing traits while the keyboard stays up means the cursor moved to another field, which starts that field with a fresh session

### Swipe Typing Rules

A finger sliding across the letter keys types the word it traces, spaced as the system keyboard spaces swiped words. The package owns deciding and decoding; the keyboard owns following fingers, drawing the trail, threading, and applying the `TextEdit`.

The gate (`SwipeGate`, with the hold and lift evidence `KeyVoxTypingHarness swipe-gate` measures):

- a finger may become a swipe only when it lands on a single letter key of the full letter page, outside the emoji search, with no held key's popup or space trackpad under way, VoiceOver off, and no other finger on the keys; another finger landing before it qualifies ends that for good, and that finger cannot swipe either, so overlapping two-thumb taps never swipe
- it meets the swipe threshold on the first sample whose straight-line distance from where it landed reaches one key pitch while its mean speed since landing is at least 1.5 pitches a second; landing within 400 ms of the last tap that typed or deleted (rollover included, a swipe's word not), the distance starts at two pitches and falls to one over that window
- meeting the threshold is not yet a swipe, since a tap rolling toward the next key meets it just before lifting: still down 25 ms later, the finger is a swipe; lifting sooner while moving at most half its fastest speed over 30 ms, as a finger slowing into a swipe's last key does, it is a swipe; lifting sooner at speed, it is undecided, and another finger landing on the keys within 500 ms of its lift makes it a tap, typed before that finger's key, while no finger landing, or the user acting anywhere but on the keys, makes it a swipe
- distances are in the live letter keys' horizontal pitch, times are `UITouch` timestamps, and every coalesced sample is checked
- a finger that never meets the threshold is exactly today's key press, slide to correct included, and an undecided finger made a tap types the key it would have typed at its lift and its trail ends at once; once a finger is a swipe its key lets go and types nothing
- with Swipe Typing off, in a field whose typing traits turn predictions off, in a typing language without a swipe model (`KeyboardTypingTraits.allowsSwipeTyping`, `TypingLanguage.offersSwipeTyping`), or while the keyboard is split (`KeyboardViewController.updateSwipeTyping`), the gate never runs and no path is kept; the package decodes no swipe in such a language either (`PredictionComputer.swipeCandidates` gives none); switching the typing language reads the field's traits again in the new language (`restartTypingInCurrentLanguage`)

Decoding and insertion:

- the path goes to `KeyboardPredictionCoordinator.decodeSwipe`, which runs `PredictionComputer.swipeWords` on the suggestion engine's queue with the words before the cursor, a word just swiped in among them (`PredictiveTypingSession.previousWords(beforeSwipeAfter:selectedText:)`), and the shift state (`SwipeWordCase`); anything typed, picked, or deleted before the word arrives first waits for it, so words and keys go in the order they were made, and a finger landing during a swipe ends it first
- a typed word in progress when a swipe ends is ended first as space would end it, autocorrection included, while a word just swiped in stays as it is; the word of a swipe before it goes in first, so the shift state reaches the swiped words in the order they were swiped
- a swiped word goes only where it was swiped (`KeyboardSwipePlace`: the field, counted on the main thread and named by the document proxy's `documentIdentifier`, and the text around the cursor when the swipe ended, or, for a finger held undecided, when it lifted): once the cursor has moved from there or another field has the keyboard, the word goes nowhere, and another field taking the keyboard drops every swipe held undecided or being decoded
- `documentIdentifier` stays the same while typing in a field and is new each time a field takes focus, a return to an earlier field included, so a swipe made before the user left a field never goes in after they come back
- UIKit declares `documentIdentifier` as always present, but a host can hand over none: on an iPhone running iOS 27.3, reading it as a Swift `UUID` stopped the keyboard as the text changed, a dictation in progress included; `KeyboardDocumentIdentifier` reads it through Objective-C, where a missing identifier is nil, and the place then names no document
- the place is recorded on the main thread after every change to the text or cursor: the host's, through `textDidChange(_:)` and `selectionDidChange(_:)`, and the keyboard's own, since every edit the keyboard makes goes through `KeyboardTextInputController`, which hands over a pending swipe before it reads or changes the text and has the place read again once it is done
- a decoded word's hand-over never reads the document proxy: it compares where the swipe ended with the recorded place, drops a word whose place moved before touching the document, and builds the edit from the text read when the swipe ended
- between the keyboard appearing or going away and the next field's state being handed over no place is read; a swipe ending then does nothing at all, no haptic, no ended word, no edit, its trail ending at once rather than fading, and a swipe already decoding goes nowhere
- the word goes in through `PredictiveTypingSession.swipeEdit` with no space after it, as on the system keyboard: swiping "hello" gives "hello"; only a word right after the cursor gets a space between them, so swiping "big" in "a |dog" gives "a big dog", and punctuation that follows gets none
- the session records what the swipe inserted, the space before a following word included, while the text before the cursor still ends with it and nothing has been typed since (`PredictiveTypingSession.endsWithSwipedWord`); a letter typed after it, a deletion into it, a suggestion tap, or a word boundary ends the record, and so does any change to the text or cursor, or another field taking the keyboard, that leaves the place a swiped word would go (`KeyboardSwipePlace`) different from the one read right after the word went in, even when the text before the cursor still ends with that word (`PredictiveTypingSession.forgetSwipedWord`)
- a word swiped right after that word goes in after a space, unless that swipe put a space after its word: swiping "hello" then "there" gives "hello there"; a space also goes before a swiped word right after a mark a picked word is spaced away from, such as a comma, and none goes before one at the start of the text, after a space or other punctuation, or in place of a selection
- space, return, or punctuation right after a word just swiped in ends it as it was swiped: the keyboard puts in only the separator itself (`KeyboardPredictionCoordinator.appliedWordBoundaryEdit`) rather than through the key's regular path, so nothing is autocorrected or revised, nothing is learned from it, and the double-space period never runs for it; one space tap gives "hello " as on the system keyboard, and in "a big |dog" gives "a big  |dog" rather than "a big. dog", while two spaces typed after a word at the end of the text still give "hello. ", since only the first space ends the swiped word; punctuation typed right after it follows the word, so "hello" then a period gives "hello."
- a letter tapped right after a word just swiped in goes in after a space, as on the system keyboard: the keyboard puts in the space and the letter together (`PredictiveTypingSession.swipedWordLetterEdit`, through `KeyboardPredictionCoordinator.swipedWordLetterEdit`), the letter in the case the shift state gives it, so swiping "If" then tapping "i" gives "If i" and swiping "hello" then tapping "t" gives "Hello t" at the start of a sentence; the letter's tap ends the swiped word's record and starts a typed word; a letter after a typed word goes in as it always does, so typing "If" then "i" gives "Ifi", and a swipe that put a space after its word, before a following word, gets no second one, so tapping "r" in "a big |dog" gives "a big r|dog"
- delete pressed right after a swipe, before anything else, deletes the swiped word whole in one press, as on the system keyboard, keeping the space the swipe put before it: swiping "hello" then "there" and pressing delete gives "hello ", a word swiped at the start of the text goes entirely, and in "a big |dog" the word goes with the space the swipe put after it, giving "a |dog" (`PredictiveTypingSession.swipedWordDeleteEdit`, through `KeyboardPredictionCoordinator.swipedWordDeleteEdit` and `KeyboardViewController.deleteSwipedWord`); only a first press does it, and only while the text before the cursor, read as delete is pressed, still ends with what the swipe inserted and nothing is selected; asking ends it, so the next press, a repeat of a held delete, and held-delete word deletion delete as usual; anything else first ends it while keeping the word's record, so the next swiped word is still spaced from it (`PredictiveTypingSession.endSwipedWordDeletion`): any other key, including shift, 123, and the emoji key, another swipe, even one that types nothing, and the microphone, all through `KeyboardViewController.endSwipedWordDeletion`; a letter, a suggestion tap, a word boundary, and anything that ends the word's record end it too
- the suggestion bar does not change while a finger swipes; once the swiped word goes in with no space after it, the bar shows suggestions for that word, as for a word typed right before the cursor, but offers no autocorrection for it, since space ends it as swiped; after a space it shows what follows the word, as it does at once for a word swiped in before a following word, which goes in with a space after it, so the text before the cursor ends in a space

What a swipe can decode to, and how it is written, is typing's:

- the typing language's bundled swipe lexicon, built from its dictionary and its swipe vocabulary (`swipe_vocabulary.txt`, the everyday words the dictionary lacks, such as "haha" and "omg", then the words of swipe.futo.org's training sentences it lacks, such as "well-known" and "Derbyshire", none of which typing offers; `Tools/KeyVoxLanguageModel/README.md`, "Swipe vocabulary"), and the user's own words searched beside it: KeyVox Dictionary entry words (contact names that are not everyday words of any selected typing language among them), text replacement shortcuts, and the learned words the bar offers
- the decoded spelling is written as typing writes a typed word: a shortcut expands, the user's words take their entry's form, a name the dictionary has as an everyday word stays as written, a learned word or a dictionary word the user gives capitals takes them, a word spelled only with capitals keeps them, the shift state carries over as it does to typed letters, and its apostrophes take the language's written mark (`TypingLanguage.writingApostrophes`)

The model (`PredictiveData/<language>/`):

- `swipe.json` names the model's key letters in its emission order, the letters it spells with other letters (`spelledLetters`), whether key paths keep doubled letters, and the beam pruning and ranking settings; `swipe_encoder.kvsw` and the optional `swipe_decoder.kvsd` are the flat fp16 weight files `Tools/KeyVoxSwipeModel/export_weights.py` writes, memory-mapped and widened to `Float` layer by layer as each swipe runs; `swipe_lexicon.kvsl` is the memory-mapped key-path trie `KeyVoxTypingHarness swipe-lexicon` builds from the bundled dictionary and `swipe_vocabulary.txt` for that model (`SwipeVocabulary.lexiconWords(of:)`), which a package test keeps identical to them
- the files live in the language's folder because a model's decoder, when it has one, reads one fixed key layout; the bundled English model has none, and its encoder alone scores any layout from its key centers, which come from the live keys mapped onto the language's default letter rows
- every size the networks run at comes from the weight files' headers and every setting from `swipe.json`, so a better model is a change of these files alone
- French and Spanish share one encoder, run `k1` of `Tools/KeyVoxSwipeModel`: `r3-ft2` fine-tuned to rank the swiped word first on English swipes moved onto the keyboard's other letter layouts, with English's `swipe.json` scoring, pruning, landing, loop, and squiggle settings, Spanish adding "ñ" to the model's letters and French spelling "œ" as "oe" (`spelledLetters`), and without English's lift settings; German's, run `g6`, is `k1` fine-tuned further on English swipes made into German words on German's layouts, with its own frequency weight and length bonus; on swipe.futo.org's German, French, and Spanish swipes, half the recording sessions held out, they decode 91.06%, 92.40%, and 95.20% first, against 88.43%, 87.29%, and 93.71% with the English encoder (`Tools/KeyVoxSwipeModel/README.md`, "Other typing languages")
- the bundled English model is run `r3-ft2` of `Tools/KeyVoxSwipeModel`: a width-144 encoder trained with CTC on swipe.futo.org's training swipes, then fine-tuned twice to rank the swiped word above the words it confuses it with; `Tools/KeyVoxSwipeModel/README.md` documents its data, training, scoring, and export, how `KeyVoxTypingHarness swipe-accuracy` measures it (92.55% top-1 on swipe.futo.org's English test split, the words before each swipe included), and the experiments behind it
- scoring is the model tools' tuned score (path log-probability over its length, dictionary frequency, length bonus) plus a context weight times how much likelier the words before make the word (`ContextLanguageScorer`), tuned on swipe.futo.org's validation swipes with their sentences; the user's own words rank with the dictionary frequency of words seen as often as typing takes the user's words to be
- words whose key paths differ only in their first key, such as "yo" and "to" or "us" and "is", are told apart by where the swipe landed (`SwipeLandingKey`, `landing` in `swipe.json`) and by the words before, since the rest of the swipe is the same for both and the model and the frequencies favor the commoner word: they trade places among themselves (`SwipeWordDecoder.rankingFirstKeys`), after the words before are weighed and after twins are ordered: the first takes the best of their scores, the next the next best, in the order of each word's score less what the landing costs its first key, so the scores the set holds, and with them every ranking against words on other keys, stay as scored, and twins, which lose the same, keep their order. Every swipe's landing counts, wherever the swipe lifts: a word loses the natural log of how much less likely the landing is for its first key than a landing on that key's center, taken from its score as it is, with landings meant for a key spread around it as a bell curve of `spread` (0.228 key pitches to each side, the key pitch across and the row pitch down) and `strayRate` (0.56%) of them landing anywhere on the letter keys, so between two keys side by side the nearer is favored, by nothing halfway between them, and a landing far from both says no more against one than the other. When words come before, they count `firstKeyContextWeight` (3) rather than the context weight in that order, each first key's words weighed by the context of the best of them, as the landing and the words before are all that tell such words apart. A word a key over from one of the words weighed in context is weighed too when it loses less than that word for the landing, so it can take its place. The figures are swipe.futo.org's validation swipes': 99.44% land within one key pitch of their word's first key's center, spread 0.228, and 0.56% farther; its training and validation swipes of a rare word whose commoner neighbor starts a key over ("us", 67 swipes) land a median 0.09 key pitches from their key's center toward the other key and nine in ten within half a pitch of it, and lift a median 0.31 from their last key whichever word they mean, so a rule that counts only swipes lifting close to a key, as the one before this did, leaves many of them out; taking the lift's miss off the landing tells the two words apart worse than the landing alone, and widening the bell for swipes that lift far from a key or start fast, which do land more loosely, raised validation top-1 by 0.01 points at most. `firstKeyContextWeight` is the validation top-1's best of 2.5, 3, and 3.5. Of those 67 real "us" swipes 59 give "us", from 35 with the rule before, and all 3 real "yo" swipes give "yo", from none, while 591 of 600 "is" swipes and 595 of 600 "to" swipes keep their word; decoded through the package, 49 of the 52 swipes recorded from "y" to "o" and from "u" to "s" on the simulator, 13 path shapes each at a sentence start and after words, give "yo" and "us", from 3 with no landing rule. On swipe.futo.org a swipe that starts on the key beside its word's first key far more often means a common word swiped loosely than the word on the landing key, so the rule alone costs validation top-1 (92.83% to 92.67% on the model bundled before); the model and the weights bundled with it make that up (`Tools/KeyVoxSwipeModel/README.md`)
- words whose key paths differ only in their last key rank by where the swipe lifted (`SwipeLiftKey`, `lifting` in `swipe.json`): a word whose last key's center lies `farDistance` (3) key pitches or more from the lift never ranks above a word ending on a key the swipe lifted on, within `nearDistance` (1) of the lift, however much likelier it is, so a swipe from "h" that lifts on "i", its edges and the gaps beside it included, ranks "hi" above "he" whenever the lift counts, which the model, whose training swipes hold 3 of "hi" and about 10,300 of "he", otherwise reads a loose swipe as. They trade places among themselves (`SwipeWordDecoder.rankingLastKeys`), last, after the landing: every such far word above a word ending on a key the swipe lifted on moves to just below the last of those, the words it passes moving up, so the scores the set holds and every ranking against words on other keys stay as scored, and words whose last keys are neither near nor far keep their order; a word ending on a key the swipe lifted on is weighed too when a weighed word on its other keys ends far from the lift, so it can take its place. The lift is the path's last sample by time, and it counts only once it lies more than `nearDistance` from where the swipe landed, as a lift nearer that may never have left the first key; it counts wherever it lies, as the key grid's key frames leave gaps between keys and above the top row that a finger lifting on a key's edge falls in. Distances run from each key's center, in the key pitch across and the row pitch down (`KeyCenterMap.pitchDistance`). The figures are swipe.futo.org's training swipes': of 251,053 swipes of words of two letters or more, half lift within 0.35 key pitches of their last key's center, nineteen in twenty within about one, and one in three hundred three or more. With the rule, validation and test top-1 measure 92.86% and 92.55%, against 92.87% and 92.56% without it: a word changes only when its last key lies `farDistance` or more from the lift and another word on its other keys ends on a key the swipe lifted on, which a swipe meaning the far word rarely does. Counting the lift more softly, every such word losing a tenth or a fifth of the natural log of how much less likely the lift is for its last key under a bell curve fit to the lifts, measured within 0.01 points of validation top-1 without it; an earlier soft ranking by the lift lost more swipes than it won (`Tools/KeyVoxSwipeModel/README.md`). On the first 600 raw training and validation swipes of "is" and "to" and the 40 of "us", decoded without the words before, the rule changes one "to" swipe and none of the others
- words whose key paths are the same, such as a word and its doubled-letter twin ("to" and "too", since a repeated letter is one key), look the same to the model and differ only by frequency and context, so they are reordered among themselves, each taking one of their places, which keeps every other ranking and the order of a word's own case and apostrophe spellings as scored; every twin of a weighed word is weighed with it
- a loop the finger makes around a key (`SwipeKeyLoop`) credits each word that has that key's letter exactly twice, whether or not a twin has it once, whatever the words before; a word with the letter three times or more gets nothing from the loop, and a word repeating a letter at a key with no loop credit goes through the rule for no loop below, weighed, for a doubled letter, only against twins the same as it at every key a loop credits it, and for a letter three times or more against every twin with it fewer times, whatever its circles elsewhere, and coming after the words that lose to a twin at fewer keys whatever its loops; a twin a loop credits at a key never loses there for being a misspelling of a tripled word, so a loop never triples a letter or brings in letters added elsewhere ("pp" not "ppp", "class" not "class's", "yes" circled at its "e" stays "yes", "possess" with either or both "ss" circled stays "possess"); a word a loop credits also loses to a word on the same keys that doubles a letter where no loop was read and lacks a credited double, when that word is written `misspellingRatio` (50) times as often, since no measure of the loop itself tells a deliberate circle from a finger turning on its way: "dropped" with a loop read at its "o" stays "dropped" rather than "drooped", while rare circled words give way to common ones ("rom" circled at its "m" gives "room", "fess" with its "ss" circled gives "fees"); measured with the earlier round 1 model on swipe.futo.org's swipes, this changed two decodes, "dropped" to right and "fess" to wrong, and on the swipe lexicon it turns 31 of 2,295 circled dictionary twins and 4 of 293 circled contact twins into the commoner word, so looping is the reliable way to swipe a doubled letter anywhere; the path is read at a steady 60 samples a second from its first sample, lined up with the key path (`SwipeKeyVisits`), and looks for a crossing near the key that turns at least three quarters of a turn, along the steps the finger moves, round a loop 0.15 to 0.8 key pitches wide, settings in `swipe.json`'s `loops`. Measured on swipe.futo.org's training swipes, such a loop marks 6.05% of doubled-letter key visits and 0.139% of single ones; the dwell and turning at a key separate doubled from single letters too weakly to help
- a squiggle over a key (`SwipeKeySquiggle`), a quick back-and-forth zigzag across it, asks for its letter doubled exactly as a loop does: every rule here that a loop at a key takes part in, the exact-double credit, the tripled letter, and the word written `misspellingRatio` (50) times as often, counts a squiggle at that key the same (`SwipeWordDecoder.doublingKeys`), and a swipe with neither decodes as before. On the path lined up as for loops, the samples within 1.2 key pitches of the key are walked in straight steps of 0.1 key pitches, each ending at the first sample that far from where it began, so a stroke straight back over the same line turns as sharply as one beside it; they squiggle when the steps turn more sharply than 135° at least three times, four where the key path itself turns more sharply than 135° at the key (the angle between the line from the previous key's center to its center and the line from its center to the next key's, which a plain swipe follows, as at the "o" of "god"; a swipe's first and last keys have none), over 0.41 to 0.69 s and 3.51 to 5.22 key pitches of path near the key, settings in `swipe.json`'s `squiggles`. It is set so that none of 408 swipes logged on a phone beside 21 deliberate squiggle swipes reads as a squiggle at any key, so a plain swipe never gains a letter from one: of those swipes' 22 squiggled keys it finds 9, 2 of them where no loop is read; the rest are too small or slow to tell from that phone's own plain swipes of the same words, whose turns and wobbles at their keys are as large, so they double only through loops, context, and the 50x rule. On swipe.futo.org's validation and test swipes it marks 4 of 496,181 single-letter key visits and 11 of 10,619 doubled-letter ones, and decoding them with context changes no swipe's top word or top three. The swipe lexicon holds no slur-class word, so no swipe gives one, plain or drawn with a loop or squiggle: the English dictionary and swipe vocabulary leave out every word a pinned profanity list's English terms tagged racial or anti-LGBTQ, or religious at strong severity or above, match whole, with their plural and possessive forms (`Tools/KeyVoxTypingModels/offensive_words.py`)
- without a loop, twins the bundled lexicon has, from the dictionary or the swipe vocabulary, are left to their scores and the words before, counted `samePathContextWeight` as below, unless one is written `misspellingRatio` (50) times as often as the other in the context model, which then wins whatever the words before, either way: "is", written about 8,350 times as often as "iss", stays "is" after "the station": "as soon" gives "soon", "my son" gives "son", "very good" gives "good", "me too" gives "too", and "turn off" gives "off", while "been", "need", "see", "all", and "hello" still win over "Ben", "Ned", "se", "al", and "helo", and "Mary", "Paris", "Anderson", and "Mr" over "marry", "Parris", "Andersson", and "mmr", at a sentence start. A letter only the user's own words double is never added without a loop, so a contact's "Mann" stays "man" whatever the words before; a word the bundled lexicon and the user's words both have, as the dictionary has "mann", ranks among its twins by the lexicon's spellings, since the user's words score with a set frequency rather than how often people write them. A letter three times or more, or a double against a twin only the user's words have, is added only when that twin is written `misspellingRatio` (50) times less often in the context model, the ratio the swipe vocabulary build leaves misspellings out by (`SwipeTwinFacts`). Over every twin in the swipe lexicon swiped without a loop at a sentence start (`SwipeTwinRuleTests`), 1,778 give the single word and 644 the doubled one, each as scored, 6 the twin written 50 times as often as the one scored first, and none of 300 contacts doubling a common word's last letter comes out
- among twins alike in loops and those rules, when words come before, the context counts `samePathContextWeight` rather than the context weight; with no words before, they rank as scored. The weight is tuned on the validation swipes that have words before, since the split's swipes without any include words from the middle of sentences whose earlier words it does not give

### Field Keys

`KeyboardFieldKeys` turns the focused field's keyboard type and return key type into the keys it shows, matching Apple's iPhone keyboard:

- the letter page's bottom row keeps the page key, emoji key, and globe it would have and changes only the space bar's and return key's places (`KeyboardFieldBottomRowKeys`): a URL field shows the dot, the slash, and the common web ending in three equal keys where the space bar was, and no space bar; an email field shows a shorter space bar and the at sign and dot, each as wide as the page key; a Twitter field shows the at sign and hash sign, each as wide as the page key, where the return key was, and no return key; a web search field shows a space bar a key gap shorter and the dot and return key splitting the return key's place one third to two
- only a web search field keeps its row on the number and symbol pages; Compact Keys and the emoji search keep their own rows
- the web ending key types the ending Apple's keyboard types for the device's region, and holding it, or the dot of an email or web search field, offers the web endings with that one first selected (`KeyboardWebEndings`, the package's `WebEndings`): the region's list from Apple's keyboard files (`PredictiveData/web_endings.json`, its language chosen by the device's languages, then the typing languages, then the region's likeliest language) sits around the key, two of its endings to the right, and farther left come the device languages' general endings the region's list lacks and then the typing languages' own, so on a US device typing English it is `.com` with .us .edu .com .net .org, and in Germany `.de`; the popup slides along to stay on the keyboard, and its selection moves as the finger moves from where it was when the popup opened, so the first selection holds however the popup slid
- every page's return key takes the field's return key type: the plain return arrow by default, a plain chevron for next and continue, and the solid blue action key (`KeyboardStyle.actionKeyFillColor`, shared with the emoji search's done key) with an arrow for go, join, and route, a magnifying glass for search, Google, and Yahoo, an up arrow for send, a checkmark for done, and a phone for an emergency call (`KeyboardReturnKeyStyle`)
- a field that turns the return key on only once it holds text greys it out and ignores taps on it while the field is empty
- a number pad field shows `KeyboardNumberPadLayout`: three columns of digits with a phone keypad's letters under them, over the decimal separator in a decimal pad, zero, and delete; where the keyboard shows the globe, the same globe key as the letter page's takes the bottom row's first place, beside the decimal separator in a decimal pad, moving on to the next keyboard on a tap and listing the keyboards while held; keys too short for the letters, such as in landscape on iPhone, show the digit alone, a key under Display Zoom judged by its size before the zoom shrinks it; number pad keys show no bubble and no held popup; upright the pad reaches across the keyboard, as the system's does, and in landscape on every display `KeyboardNumberPadGeometry` makes it as wide as the screen less `KeyboardStyle.numberPadLandscapeScreenSideInset` at each side, never wider than the key grid and across it where the screen leaves no width, centered in the key grid, which the system centers on the screen, as the system's number pad is; an iPad's floating keyboard follows the same rule, but the full-width iPad keyboard shows no number pad: a numbers-only field opens the number page there, upright and on its side, as the system's keyboard opens its full keyboard's numbers page there while its floating keyboard shows the number pad (`KeyboardDisplay.showsNumberPad`), and the field moves between the two as the keyboard docks or floats; while the keyboard is split the pad is as wide as the system's split number pad, scaled to the key grid, at the grid's right edge, or its left edge with the left-handed number pad on (see Split Keyboard); the pad's rows ignore the safe area, which would otherwise shorten the bottom row over the home indicator
- secure, password, phone pad, and name phone pad fields never reach the keyboard: iOS shows its own keyboard there even while KeyVox is selected

Prediction threading:

- typing state lives on the main thread; suggestion work runs on a serial background engine and is published only when no newer request was made while it ran
- the text is never reread when background work finishes, because the host may be replacing the field's document state at that moment
- a word boundary uses the current result, or computes it synchronously when it has not arrived, so a fast space never skips an autocorrection; the previous-word revision is worked out ahead in the same way
- contested-tap checks for space, return, shift, delete, 123, the emoji key, and the typing language's accent key landing close to a letter run on a separate engine, start when the finger lands, and are skipped off the letter page, during the emoji search, for repeats, for a character picked from a popup, and when the field allows no predictions; a touch on the delete key itself always deletes, and only a touch in the gap beside delete is judged against nearby letters; a touch on the accent key goes to the nearby letter, before a word or inside one, unless what the key would leave is a real word or begins one and is likelier
- suggestions are worked out only while they are shown; a word boundary still works out its autocorrection on the spot when they are hidden

Word around the cursor:

- a word the user taps out right before another word is suggested for on its own, and a suggestion tap replaces only the tapped letters and keeps the word after them
- a word the cursor was moved into, or a selected word, is suggested for as a whole

Vocabulary:

- personal vocabulary combines KeyVox Dictionary phrases with the system supplementary lexicon's known names and text replacements; the dictionary is applied at once and the lexicon again on the main thread whenever the system answers
- every appearance of the keyboard has a controller of its own, while its process lives on: its predictions go once it is off screen, since the system keeps the controller until the next one has appeared, and their engines, with the vocabulary they were last handed, wait for the next one (`KeyboardSpareEngines`), which starts them with its own language and learned words and that language's default keys until it reports its own; keyboards on screen at once, as in two apps, each have engines of their own, engines wait only while no keyboard is on screen, and ones that failed to load or to take something in are not kept
- each field reads the dictionary when its file changed and asks the system for its entries again, and the vocabulary is built and handed over only when the dictionary's phrases, the known names and text replacements, or the selected languages changed (`KeyboardVocabularySources`), whatever order the system lists its entries in, which differs between answers. Learned words handed over again unchanged cost nothing either
- a known name, such as a contact's, that is an everyday word of any selected typing language is only kept as typed in every one of them, as its own language keeps it, and one that is such a word written without its apostrophe is left out, so it never comes up in another language's suggestions or swipes or draws corrections toward its capitals; a name a language spells only with capitals is no everyday word of that language. `KeyboardEverydayKnownNames` works this out on the suggestion engine's queue (`EverydayKnownNames`), opening each selected language's dictionary on its own (`TypingLanguageDictionary`) and letting it go once the names are checked, and hands the answer to both engines with the vocabulary; it is worked out again only when the known names or the selected languages change (the selected languages are among the vocabulary's sources, so a changed selection hands it over again), so a change of language reuses it
- learned vocabulary from the active language's typing memory is handed to suggestions whenever it changes and when the language changes
- pressing and holding a suggestion forgets a learned word or learned capitals; holding a word of one of the user's KeyVox Dictionary entries also forgets that the user turned down the entry's way of writing it, so the entry's capitals apply again after the user kept a typing of it in other capitals; the user's own vocabulary itself is never forgotten this way
- corrections, predictions, and swipes come from the typing language the keyboard types in, `KeyboardTypingLanguage.current`, aimed at the keys of its layout; the bundled languages are English, German, Spanish, Latin American Spanish, French (France), and French (Canada), each with a swipe model, the regional variants their shared folder's

Shift and letter case:

- `KeyboardLetterCaseController` owns lowercase, shifted, and caps-locked states; a tap shifts the next letter and a quick second tap locks caps when the Enable Caps Lock setting allows it
- the field's autocapitalization type, unless the Auto-Capitalization setting is off, re-derives the automatic shift from the text before the cursor after each change; caps lock is kept
- sentence and every-letter fields both shift only at sentence starts, as the typing language's `startsSentence(after:)` (`TypingTextContext.startsSentence(after:rules:)`, by its `TypingTextRules`) reads the full text before the cursor; quotation marks stay with the sentence they open or close, as do the language's sentence opening marks, so Spanish "¿" or "¡" typed where a sentence starts keeps the shift, as Apple's Spanish keyboard does ("¿Cómo"), while "Hola, ¿" stays lowercase; attachment placeholders are skipped; where the quote key types a space inside its marks (French `« `), the opening mark keeps the sentence start only together with that space, so `«` picked from its popup, with or without a typed space after it, starts the word in lowercase, as on Apple's French keyboard

Keys and characters:

- holding a key that offers held-key characters opens its popup after the hold duration; lifting on a cell types that character exactly as shown, and moving far enough below the popup closes it without typing
- a letter picked from a held key's popup counts, for corrections, as a tap at the center of the key held to pick it, so the word's touches keep lining up with its letters; the corrector aims a letter no key types, after its accents are set aside, at the key whose popup offers it (`KeyCenterMap.offeringKey(of:)`, from `HeldKeyCharacters.letterKeysOfOfferedLetters`), so a word with German "ß" picked from the "s" key, or French "œ" from the "o" key, keeps it
- the apostrophe and quote keys type the typing language's smart quotes (`TypingLanguage.quotes`) unless the character was picked from a held key's popup; in French (France and Canada) the quote key types `«` and `»` with a no-break space inside (`« oui »`), while `«` and `»` picked from its popup go in alone, as on Apple's French keyboards
- in a typing language with an accent key (`TypingLanguage.accentKey`, French in both its regions), the letter layout's accent key, beside the letters on AZERTY-French and in row 2 of QWERTY-Accents, shows and types what Apple's keyboard does after the text before the cursor: after a letter one of its marks goes on, the mark that makes the word one the dictionary knows (the likeliest), else the apostrophe when the word begins elided words other than names, else the letter's usual mark from `language.json`; the apostrophe after any other letter; its own character with no letter before it; a mark typed with it or picked from its popup goes on the letter before the cursor (`AccentKey.edit(placing:after:)`), and is typed as it is where no letter takes it; the dictionary is asked with the word's apostrophes written straight, as it writes them (`TypingTextRules.straightApostrophes`), so a word after the keyboard's curly apostrophe gets the same mark; while the emoji search is open the key works on the search's text, showing what it types after it and putting its marks on the search's last letter; an apostrophe it types records its tap as a letter's does, since it belongs inside the word (`TypingTextRules.isWordCharacter`), so an elided word's taps keep lining up with its characters; the key is relabeled at once with the dictionary-free choice and then, where predictions run, with the dictionary's, worked out on the engine's queue and shown only while the text is still the one it was worked out for
- the double-space period runs only when the period-shortcut setting is on and nothing is selected
- a held delete key repeats on `KeyboardDeleteRepeatSchedule`, switching from characters to whole words, after a press that deletes one character, or a swiped word whole right after its swipe (see Swipe Typing Rules), and keeps repeating even once the finger slides off it; its press plays the keypress haptic on lift and repeats play theirs as they delete
- when a host shows only part of the text before the cursor, word deletion deletes one more character to make the host reveal the preceding text before deleting the remaining words
- in a field that deletes smartly (smart insert and delete on, or left at default with a keyboard type that keeps it on), delete removes a selection by typing a space over it and deleting that space, then removes the neighboring plain space, if any, that `KeyboardSmartDeletion` names from its bundled character lists, so the text read around the cursor stays in step with the field
- letter and character keys, held-key popups, emoji, and a swipe ending (once, when the swipe goes to the decoder) play the Core Haptics text-input tap; other keys keep the keypress haptic

### Keyboard Typing Memory Rules

- what the keyboard learns from typing (turned-down corrections, learned words, and learned capitals) is kept per typing language: `KeyboardTypingMemory.current` is the `TypingMemory` of the language the keyboard types in, for every keyboard view while the extension runs, and only that language's memory is loaded; a change of language loads the new language's memory, and the one let go still saves its last change; switching back to a language before that save is made and written takes its memory back instead of loading the file, which doesn't hold that change yet
- the typing session learns into the active language's memory, and suggestions, autocorrection, and swipes use only its learned words; the user's own words (KeyVox Dictionary entries, contact names, and text replacement shortcuts) are shared by every language
- English's memory is the original `Keyboard/typing-memory.json`, read and saved where and as it always was, so what the keyboard learned before it had languages stays English's untouched; every other language's memory is `Keyboard/typing-memory-<language>.json` beside it (`KeyboardTypingMemoryLocation`)
- each memory saves a moment after each change, off the main thread, under the reset generations it was loaded with: every language's (`KeyVox.KeyboardTypingMemoryResetGeneration`, stored in the file as before) and its own language's (`KeyVox.KeyboardTypingMemoryLanguageResetGenerations`)
- `KeyboardTypingMemoryReset` in the containing app increments the generation before removing a file, so a keyboard still holding the old memory never saves over the reset: resetting every language increments the shared generation and removes every language's file, and resetting one language increments that language's count and removes only its file
- the keyboard adopts a newer reset generation, clearing its memory, when it appears, when the extension host becomes active, and when it switches to a language
- the Keyboard settings screen's Reset Learned Words action routes through the confirmation presented by `MainTabView`; the KeyVox Dictionary is not affected. With one typing language it resets every language's memory with the confirmation's original wording, as the button always did; with several, it opens a menu of the selected languages and All Languages, and the confirmation names the choice and resets only it (`KeyboardTypingMemoryResetScope`)

### Emoji Keyboard Rules

`KeyVoxEmoji` owns emoji data, search, suggestion-bar emoji, Frequently Used ranking, and two-person tones. The keyboard owns drawability, persistence, presentation, and typing.

- the emoji key opens the emoji page in the key grid's place, with the search field in the toolbar's place, so the keyboard keeps its height
- the page's leading bar key is 123, returning to Compact Keys or the number page, when Compact Keys is the mode underneath or Open on 123 is on, and ABC, returning to the letters, otherwise
- emoji show only when the system emoji font draws them as one picture
- the Frequently Used section is computed when the page opens and does not reorder while it stays open
- an emoji typed from the page, the search, or the suggestion bar counts toward Frequently Used
- each emoji shows and types in the skin tone last chosen for it; holding an emoji with skin tones opens its picker, and a two-person emoji opens a picker that stays open for taps and draws unchosen people as solid gray silhouettes
- tapping the search field starts the emoji search over the letter keys, lowercase, with a results row that makes the keyboard taller; keys type into the search instead of the document, results show the Frequently Used emoji until a non-space character is typed, a tapped result types into the document while the search stays, and done or the keyboard disappearing ends the search on the letter keys
- the suggestion bar offers emoji for the word before the cursor in the user's chosen tones, most used first, once the user has typed an emoji, and keeps offering them after the keyboard starts again
- the search and the suggestion bar's emoji are in the language the keyboard types in, as the system emoji keyboard's search follows the keyboard's language: `KeyboardEmojiSearchIndex` and `KeyboardEmojiPredictionsIndex` read that language's data from `KeyVoxEmoji` (`bundled(language:)`), a regional variant without its own reading its language's, and keep only one language's at a time; a change of language, as the space bar's slide makes, lets the bar's old language go and reads the new one's where the field offers suggestions, and otherwise when the search next opens, and the search reads the new language's the next time it opens, ignoring any request a later one replaced; until each is read the bar offers no emoji and the search finds none, never another language's
- a suggestion-bar emoji that would blend into a dark key, with most of it too close in color to the key's color in the current theme and appearance, gets a soft glow in the keys' label color; every other emoji shows unchanged
- every emoji the keyboard shows or measures, on the page, in the search results, in the suggestion bar, in the pickers, in the glow check, and in the two-person silhouettes, is drawn by the one shared `KeyboardEmojiGlyphRenderer`, never as text: drawn as text, each emoji's picture stays in the system emoji font's cache, which nothing public empties, so browsing kept growing the keyboard's memory toward its limit
- the renderer draws with a private copy of the emoji font, replaced every 32 emoji and once drawing pauses, which frees what it cached, keeps finished pictures in a 2 MB cache, and is emptied on a memory warning
- shown emoji sit where a centered label drew them, the suggestion-bar glow is drawn into the emoji's picture with the same shadow text drew, and emoji that are measured rather than shown are drawn exactly where text drew them, pixel for pixel, so the glow decision and the silhouettes are unchanged
- turning the Emoji Keyboard setting off removes the emoji key, closes an open emoji panel, and stops suggestion-bar emoji
- under Display Zoom the emoji page, its bar, the search field and results, and the pickers shrink by the zoom, so they keep the rows and the size on screen they have with Display Zoom off

### Keyboard Clips Drawer Rules

`KeyVoxClips` owns the clip model, filters, starred order, grid rules (`ClipGridSlots`, `ClipGridColumns`), drag ordering (`ClipReorderArrangement`), and snapshot format. The containing app owns the clips and Scratch. The keyboard never opens the KeyVox database. Both drawers share filtering, layout, growing, reordering, and scrolling.

- the Clips toolbar button (`KeyboardToolbarButton.clips`, the Clips mark, a `KeyboardSettingsToggleButton`) opens the drawer on a tap and closes it on the next; it shows the toggle buttons' on look for as long as the drawer is open, in every theme and appearance
- a press and hold on the button types the first tile, a starred clip or Scratch, exactly as saved, with the success haptic, without opening the drawer, and closes the drawer if it is open; when that tile has no text it changes nothing and plays the medium haptic, as a dictation change that cannot apply does
- the drawer (`KeyboardClipsDrawerView`) lies beneath the keys, over the key grid's frame, so the keyboard keeps its height and the toolbar keeps its buttons; while it is open the suggestion bar and the rescued-dictation bar do not show, and a keyboard in Compact Keys lays out at the full keyboard's size, returning to Compact Keys when it closes
- what it shows comes from `KeyboardStarredClipsStore`, read each time the drawer opens, when the host app comes back to the front while it is open, and for a press and hold: `Clips/starred-clips.json`, as the containing app last wrote it, with an order the drawer left for the app (`KeyVox.Clips.PendingStarredClipOrder`) laid over it until the app has saved it. The keyboard holds no clip while the drawer is closed, and shows nothing starred and an empty Scratch before the app has written the file
- the source holds the starred clips and Scratch in saved order (`StarredClipOrder`), Scratch after the starred clips until it, or a starred clip past it, is moved. A filter projects the source without changing its order or section indices; a color or shape pick excludes Scratch, and the Scratch filter shows only Scratch. The first result takes the lead slot even when only unstarred clips match in the app. The toolbar shortcut always reads the first saved tile
- a pull on the list brings the bar into view above the first tile; releasing once the whole bar shows, or choosing Show Filters with VoiceOver, opens the filters when clips exist. The bar stays outside the scrolling viewport until cleared and closed, and closing gives its room back to the list. Both drawers anchor the controls on the saved toolbar layout’s microphone side. Only the options scroll horizontally, and switching pickers opens the row scrolled just far enough to show that picker's pick. When a picker's choices change while it shows, its options update in place. `KeyboardClipsDrawerFilterLayout` supplies the viewport used for edge fades, growth, empty text and reorder scrolling
- `ClipFilter` combines one optional color and one optional shape. A tap picks only the option tapped, and selecting the same option again removes it. Switching pickers keeps both selections. `ClipFilterOptions` derives each set of choices in declaration order using only the other selection. The Scratch filter clears both picks when turned on, a color or shape pick turns it off, and closing clears it. A refresh keeps the mode and valid picks, removes missing picks and clears both if each survives separately but the pair no longer matches. Closing the drawer releases the source, filter state and tiles
- filter changes wait for a held tile, close any swipe action and return the list to the start. `KeyboardClipsDrawerView+FilterFlip` turns visible departures and arrivals by position, using the key wave in reading order and reversing it on clear. Reduce Motion uses the shared crossfade. During the transition tile input stops, departing tiles leave accessibility and further selections combine into the latest request. Only visible departures are retained through the transition. Star, delete and sync updates retain their ordinary content handling
- `KeyboardClipsDrawerLayout` uses the window width and `ClipGridColumns` in both drawers. It follows the layout direction and skips empty sections. Scratch last in its run sits on a row of its own after the clips (`ClipGridSlots.trailingIndex`); anywhere else it takes a slot like a clip
- a clip's color comes from `ClipColor.systemColor` in the keyboard's own appearance, and the tile's measurements from `ClipRowLook`, shared with the app's Clips drawer. The user's words are set in the typeface chosen for pages in the app, not its text size or line spacing
- with no starred clip the drawer shows Scratch and, under it, one line that says where clips are made and starred (`noClipsText`); when clips are starred and the Scratch filter leaves only Scratch, the line is the Clips slogan instead (`emptyText`). The line wraps, and is the keyboard's only Scratch and Clips guidance
- a tap on a tile shows its held-down look, the list taking no other touch meanwhile, then types its text exactly as saved, through the same path a typed character takes with `typesExactly`, with the character-key haptic, and closes the drawer; a tile with no text, as Scratch is while empty, changes nothing, plays the medium haptic, and leaves the drawer open
- with no filter selected, a long press (`ClipRowLook.liftDelay`) on a starred clip or Scratch lifts it and a drag in any direction moves it among them: it would land in the slot its middle is over, it takes that slot's width as it goes, and the other tiles move to the places they would have (`ClipReorderArrangement`), every slot sized as the tiles would land, so Scratch landing last takes the bottom row, with the character-key haptic each time the place it would land changes; a tile moved to the first place becomes the one a press and hold types. An active filter prevents lifting, so filtered positions can never reach the saved order. A lifted tile is opaque, so the tiles it passes over do not show through it. The list does not scroll under the finger while a clip is lifted; a clip held past the top or bottom of the part of the list that shows whole scrolls the list that way (`KeyboardClipsDrawerAutoscroll`), the clip staying under the finger. Letting go leaves the new order for the app (`KeyVoxIPCBridge.writePendingStarredClipOrder` and the `starredClipOrderChanged` notification), and the drawer and the press and hold go by it at once
- a long press still grows any tile, including a filtered result or Scratch, whose text is cut off on its one line (`KeyboardClipsDrawerView+Grow`) to show more of its text: to the drawer's width, and to two rows only when one full-width line does not hold the text, over its neighbors, which do not move, so a tile in the leading column grows toward the trailing side and one in the trailing column toward the leading side, always inside the part of the list that shows whole (`KeyboardClipsDrawerLayout.grownFrame`); a grown tile shrinks back once a drag starts, if it lifted, or when it is let go, and the list does not scroll while a tile is grown
- opening turns the keys away in a wave to show the drawer and closing turns them back over it (`KeyboardKeyGridView+DrawerFlip`, on `KeyboardKeyFlipTransition`), and the keys take no touches from the moment they start to turn away until they start to turn back. The drawer shows only where the wave has passed (`KeyboardDrawerWaveReveal`)
- the opening wave starts on the side of the toolbar the Clips button is on (`KeyboardToolbarLayout.isInRightHalf(space:)`), and the closing wave runs back to that side
- with Reduce Motion the keys and the drawer fade instead; a keyboard that is off screen, or in Compact Keys, whose layout changes under the drawer, changes over at once
- dismissing the keyboard closes the drawer immediately. An open drawer keeps its filters when the host becomes active again in the same presentation. A new keyboard presentation starts without filters

### Keyboard Theme Rules

`KeyVoxKeyboardThemes` owns the theme identifiers, the per-platform catalog, and each palette. The keyboard owns only turning palette colors into UIKit colors and applying the saved theme.

- the available themes are KeyVox, the default, and Classic, whose neutral keys follow the system keyboard in light and dark
- a missing or unknown saved theme resolves to KeyVox in both the containing app and the keyboard
- the controller applies the saved theme as a `KeyboardThemeTrait` trait override; themed `UIColor`s resolve from that trait together with the light or dark appearance, and themed views re-render on changes to either trait
- the palette colors the letter, special, and toolbar keys, key popups, the cancel key's border, and the microphone button, and styles the swipe trail (`KeyboardThemeSwipeTrail`)
- `KeyboardSwipeTrailView` reads the trail style from the active theme's palette when each swipe starts and draws nothing styled of its own
- the trail shows from where the finger landed once the swipe gate counts it as traveling (half a key pitch from where it landed), and from then its key shows no popup; a finger that turns out to be a tap, or that another finger's landing keeps from swiping, loses its trail at once
- the Classic theme's light swipe trail draws its stroke, head dot, and glow in the same shared color as the microphone, so the two always match
- the trademark-protected logo bar reads its microphone, microphone background, and light-appearance inner outline from the themed `KeyboardStyle` colors while its drawing stays in `KeyboardLogoBarView.swift`

### Text Insertion Rules

`KeyVoxTextComposition` owns deterministic editor-adjacent capitalization, calendar-date and link-prefix protection, leading spacing, quotation-mark, sentence-boundary, terminal-punctuation, and trailing-separator policy. It accepts platform-neutral adjacent-text context and returns finalized text plus any required following-code-point deletion as data; it never reads `UITextDocumentProxy` or inserts text.

`KeyboardInsertionSpacingCoordinator` converts the keyboard's preceding-text snapshot into the shared context and stays intentionally thin:

- do not prepend a space after existing whitespace
- do not prepend a space before incoming punctuation
- do prepend a space after word-like or trigger-punctuation contexts when needed

`KeyboardInsertionCapitalizationCoordinator` supplies the keyboard's preceding-text snapshot and casing-preservation decision to the shared policy. It does not replace the all-caps override owned by the dictation pipeline.

`TerminalPunctuationCompositionPolicy` resolves finalized dictation against the first character following the insertion or selected span:

- an incoming terminal period is removed when supported non-quote punctuation already follows
- a matching incoming question or exclamation mark is removed so the existing mark is reused
- a differing incoming question or exclamation mark signals that the following punctuation must be replaced

`TrailingSeparatorCompositionPolicy` then resolves the punctuation-normalized dictation against that same following character:

- append one space when the dictation has no trailing whitespace and a following letter, number, or emoji would otherwise be joined to it
- preserve dictation that already ends in whitespace
- do not add a separator before following punctuation, symbols, whitespace, or the end of the document

`KeyboardTextInputController` remains the insertion owner. It calls the capitalization and leading-spacing coordinators, captures the document proxy's following character once, applies the shared punctuation result followed by the shared trailing-separator result, and inserts the finalized text. When punctuation replacement is required, it first replaces the selected text, then advances over and deletes the old following punctuation so selection semantics remain correct.

`KeyboardTextInputController.apply(_:)` is the only path for typing-session `TextEdit` values. It deletes and retypes only the end of the replaced text that the edit changes, so an edit that keeps the start of a field's text never empties the field first, and it moves past and deletes any following characters the edit names.

### Keyboard-Owned Local State

The keyboard extension locally owns:

- Caps Lock latch
- letter-page shift and caps-lock state
- haptics preference
- dictionary casing preservation helpers
- interaction-haptics execution
- typing memory, Frequently Used emoji ranking, and chosen emoji skin tones

These remain extension-facing conveniences, not app-owned business logic.

## Localization Contract

KeyVox ships in English (the development language), German (`de`), Spain Spanish (`es`), Latin American Spanish (`es-419`), France French (`fr`), and Canadian French (`fr-CA`). The project's `knownRegions` lists all six.

Every catalog entry with an `es` translation also carries a full `es-419` translation. It repeats the Spanish text and uses Apple's Latin American wording where the regions differ, such as `Configuración` for Settings, `Permitir acceso completo`, `presiona`, `agrega`, and `No se pudo`, so the names match the user's own iPhone. A new Spanish string gets both entries.

Every catalog entry with an `fr` translation also carries a full `fr-CA` translation the same way. Canadian French drops the space before `?` and `!` (the space before `:` and inside `« »` stays) and uses Apple's Canadian names where they differ, such as `Événements en direct`, `émoji`, `courriel`, `Contact prolongé`, and `Appuyez de façon prolongée`. A new French string gets both entries.

Each target owns its String Catalog:

- `KeyVox iOS/Resources/Localizable.xcstrings`: containing app text
- `KeyVox iOS/Resources/InfoPlist.xcstrings`: the microphone permission prompt, plus the app names Xcode extracts from the Info.plist, marked not to translate
- `KeyVox iOS/Resources/AppShortcuts.xcstrings`: App Shortcuts phrases
- `KeyVox Keyboard/Localizable.xcstrings`, `KeyVox Share/Localizable.xcstrings`, `KeyVox Widget/Localizable.xcstrings`: extension text
- shared packages that show text own `Sources/<Package>/Resources/Localizable.xcstrings` (KeyVoxCore, KeyVoxStyleRewrite, KeyVoxWhisper, KeyVoxParakeet, KeyVoxTTS)

Writing user-visible text:

- SwiftUI `Text` literals carry a translator `comment:`. Every other user-visible string, including `*Copy` enum values, status text, error descriptions shown to the user, VoiceOver labels, hints, and values, and keyboard UIKit labels, is created with `String(localized:comment:)`. Copy stays beside the view that renders it.
- Comments say where the text appears, what it is, and what each placeholder holds.
- Identifiers, raw values, keys, file names, logs, diagnostics, model instructions, and text that code compares are never localized. When a raw value doubles as an identifier, a separate display property carries the translated name (for example `DictionarySortMode.title`).
- Brand names stay English: KeyVox, KeyVox Speak, KeyVox Vibes, Vibes, Speak, Polished, Casual, Chill, Compact Keys, Whisper, Parakeet, Speak Anywhere, and the installed shortcut names Toggle KeyVox Dictation and Speak Anywhere. Brand-only text uses `Text(verbatim:)`, and catalog entries that are only a brand name, a placeholder, or a symbol are marked `shouldTranslate: false`.
- Counts use one interpolated `String(localized:)` with an integer argument and plural variations in the catalog, including the English singular, never a `== 1` branch. Percentages use `.formatted(.percent…)` and durations use `DateComponentsFormatter`, so separators, spacing, and units follow the user's language.
- Approximate download sizes live in `ApproximateDownloadSize` as byte counts and are written with `.formatted(.byteCount(style: .file, allowedUnits: .mb))`, so units follow the user's language (for example `Mo` in French). Sentences take the size as a placeholder instead of typing it.
- Promotion cards show `PromotionCampaign.copy(forLanguage:)` for the language the app is showing (`Bundle.main.preferredLocalizations.first`).
- Kanit has no narrow no-break space (U+202F), which French number and file-size formatting uses. Formatted counts and sizes shown in the app font pass through `AppTypography.fontSupportedSpacing(_:)`, which swaps in the regular no-break space.
- The setup and onboarding videos have English words drawn into them. When `SetupVideoCaption.isShown` (the app shows a language other than English), a translated caption appears under every video with words: the dictation shortcut guide's and the Speak Anywhere steps' video pages show each page's `videoAccessibilityLabel` sentence, and the Enable Keyboard screen, the keyboard tour, and the KeyVox Speak paste page each have their own caption. The video is hidden from VoiceOver while its caption shows, so the sentence is read once. Videos without words (ShortcutHero, ShortcutHeroGlow, ReturnToHost, the keyboard Languages settings' language switch video) have no caption. English shows no captions.
- Vibes rewrites English dictation only. `StyleRewriteStyle.languageSupportNote` is the single source of the English-only note on the Style tab and the KeyVox Vibes intro. Vibes style names and example sentences stay English, and translated text must not suggest Vibes rewrites another language.

Packages:

- Package text uses `NSLocalizedString(_:bundle:comment:)` because `String(localized:)` is not available in the Android Swift SDK that also builds these packages. KeyVoxTTS, which only Apple apps build, follows the same pattern and reads its catalog from `Bundle.module`.
- KeyVoxCore reads its catalog through `KeyVoxCoreResources.bundle`. KeyVoxWhisper and KeyVoxParakeet read theirs through `KeyVoxWhisperLocalization.bundle` and `KeyVoxParakeetLocalization.bundle`, which use the package bundle on Apple platforms and the English text written in code elsewhere, because SwiftPM's `Bundle.module` stops the process on hosts that do not ship the resource bundle.

Catalog workflow:

- Building in Xcode fills each catalog from the source. A command-line `xcodebuild` writes the extracted `.stringsdata` files but does not update the catalogs; run `xcrun xcstringstool sync <catalog> --stringsdata <files>` with the target's `Objects-normal` output to update them.
- After changing a package catalog, clean the build folder before checking an app build; an incremental app build can keep a package resource bundle compiled before the change.
- Translations that a native speaker has not reviewed are stored with the `needs_review` state. They still ship.

## App UI Contract

The containing app is intentionally thin, but it is no longer a minimal debug shell.

Current app-owned surfaces:

- `HomeTabView`: filesystem-grouped Home feature with `HomeTabView.swift` for the main Home composition and a dedicated `HomeTabView/TTS/` split for copied-text playback layout, transport presentation, transcript behavior, and the one playback bar used for live and replay playback
- Home copied-text playback UI stages status/warning rows, spinner-to-progress handoff, transcript expansion/collapse, and preparation progress so content does not snap, drift, or bleed through card animations.
- The Speak card's header (`TTSCardHeaderLayout`) holds the title, the controls, and the voice. The share button (`TTSShareAudioButton`) is drawn over the voice row, so the card's height does not depend on it. `ShareSheetPresenter` sits under the button: it opens the system share sheet over whatever is on screen, pointing at the button, and drops a file that arrives while the card is off screen.
- Scrollable text surfaces that need a tinted indicator should use the shared `AppTintedScrollView`, `AppScrollMetrics`, and `AppTintedScrollIndicator` components under `Views/Components/App/`. These components keep SwiftUI's native scroll indicator hidden and derive thumb progress from `ScrollGeometry.visibleRect` rather than raw offset guesses so the thumb reaches the scroll box endpoints deterministically. `AppTintedScrollView` can also fade its content out at an edge more content continues past (`AppScrollEdgeFade`), let content that the system scrolls on above its top edge, under a bar, show and fade out there instead of being cut at that edge, and outline the thumb for a light background.
- `AppTranscriptBox`: the one transcript box the Home Speak Copied Text and Latest Transcription cards share, so the two always match: selectable text with Full Screen, Copy, and Close buttons. Copy is always there; Full Screen and Close show only when their actions are given. The Speak card gives both; the Latest Transcription card gives neither, and its empty and processing states use the same surface without buttons. The Speak card's Show Transcript toggle and its saved state are unchanged, and the box's Close button does what the toggle does.
- `Views/Page/` and `PageLookStore`: the shared full-screen page layer reused by full-screen text pages (`SpeakReaderView` and `ScratchView`) and the clip editor. It owns the look presets (`PageTextSize`, `PageTheme`, `PageFont`, and `PageLineSpacing`; the typefaces live in `App/Page/PageFont.swift`, which the keyboard shares, and their app fonts and names in `Views/Page/PageFont+AppFont.swift`), page measurements (`PageLayout`), shared toolbar and look-panel wording (`PageCopy`), the plain-text editor (`PageTextEditor`: the page look on typed and pasted text, formatting stripped from paste, keyboard focus on first appearance when its page asks for it, a swipe down that puts the keyboard away, and an optional placeholder an empty editor shows where writing begins, a faint label in the page look that is never part of the text and that VoiceOver reads as the empty editor's value), the shared navigation toolbar (`pageToolbar`, `PageToolbarButton`, and `PageToolbarLeadingContent`/`@PageToolbarLeadingBuilder`), the look panel (`PageLookPanel` and its rows, tiles, placement, transition, and edge), a page's drawer (`PageDrawerPlacement`), and what shows either panel (`PagePanelPresenter`, `PagePanelOverlayView`, `PagePanelPresentationController`, `PageLookPanelHostingController`, `PageLookPanelBackgroundView`, and `PagePanelCorners`).
  - `pageToolbar` follows the shortcut guide's pattern (`shortcutSetupNavigationBar`): Reading Options first on the leading side, caller-supplied leading items after it as separate top-bar leading `ToolbarItem`s (`PageToolbarItem`), and Close alone on the trailing side. The system places the items on each device, the iPhone Duo's cover-display strip included, and the toolbar has no placement code of its own, so the buttons must keep the system's own toolbar button style; a plain button style pins them to a bar across the top.
  - The system moves buttons that do not fit into its More menu, which lists only titled buttons, so each button is titled with its accessibility label. The system draws a titled button's icon in the button's tint, so the tint (`PageToolbarIconTint`) is the page's color where the page marks its stack (`PageToolbarIconTintMarker`) and the menu's text color in the More menu, which sits outside the page's navigation stack. A titled button's SwiftUI label frame is off-screen, so Reading Options, the one button whose frame is read, keeps its icon alone and always stays in the toolbar.
  - The look panel and the drawer are a page's panels, shown by `PagePanelPresenter` beside the frame Reading Options reports, which stands for the toolbar's row or column of buttons (`pageToolbar` reads which from where Reading Options sits), never past `PageLayout.panelMargin` above the keyboard. They are not popovers: a popover opens from where its button would sit in a bar across the top, not where the system drew it, and is kept beside the cover display's column where the keyboard covers it. `PageLookPanelPlacement` puts the look panel across the buttons from Reading Options, covering none of them, above the keyboard. The drawer grows out of the leading item the page names (`drawerItemIndex`), whose frame comes from its bar button (`PageToolbarBarItem`) since the system draws it; `PageDrawerPlacement` gives it all the room on the far side of the buttons, clear of the status items and of the safe-area strip a column of buttons sits in. On iOS 26 and later the drawer's bottom corners follow the screen's, never less round than its top ones: `PagePanelOverlayView` reads the radius the system works out and `PagePanelCorners` gives it to everything that draws the panel, with the extra room the drawer's list keeps from rounder corners.
  - The look panel's layer goes on the window, above the page, so the keyboard stays up beside it: a presented screen puts the keyboard away, and a layer inside the page lets a swipe outside the panel close the page. The drawer is presented (`PagePanelPresentationController`), so the keyboard is put away while it is open, and its `PageLookPanelHostingController` takes the status bar style of the page it is presented from. A touch outside the look panel closes it as the touch starts, a tap outside the drawer closes it, the VoiceOver escape gesture closes either, VoiceOver stays inside a panel's layer and moves into the panel as it opens, and the presenter says when a panel is gone, so the page can present something else after it. A panel brings its own opening, matched to the system popover (`PageLookPanelTransition`), started once it is placed and before it is first drawn: at once for the look panel, and from `PageLookPanelHostingController`'s `viewIsAppearing` for the drawer, since a presented screen is not in the view hierarchy when the present call returns.
  - `PageLookStore` (`App/iCloud/`) owns the four shared page look choices and whether the Speak reader's dock shows (`SpeakReaderDockVisibility`): it saves each to its existing `KeyVox.App.SpeakReader…` App Group key as it changes, publishes it so an open page follows a change from another device, and falls back to the default for a missing or unknown saved value. It is its own store rather than part of `AppSettingsStore` because that store is also compiled into the Transcription AU extension, which has no use for page colors, fonts, and wording.
- `ScratchView` is a full-screen plain-text page presented by Home from the leading Scratch mark button or `keyvoxios://scratch`. It shares the reader’s page look, look panel, and toolbar; the Clips drawer button is the second caller-supplied leading item, which the drawer opens from. Add and Clear are off while the page is empty; Add draws its own turned-off icon (`PageToolbarButton`'s `isEnabled`), because the system's turned-off icon for the toolbar's dark scheme does not show on a light page. Clear presents the shared destructive confirmation on the cover. The editor gives an empty page keyboard focus when it opens and strips formatting from paste. `PageTextCount` supplies word and character counts for the bottom strip; the strip and the bottom toolbar are hidden while the keyboard is up. Add opens a new clip's shape and color pickers (`ClipLookPickers`, the clip editor's own) above the page's text; while they are open the page toolbar shows none of its buttons (`pageToolbar`'s `showsButtons`) and the page shows the clip editor's Delete and Save in their place, with no bottom toolbar. Save saves the Scratch text exactly as written as a new clip in the chosen shape and color, closes the pickers, and leaves the page blank once the clip is kept; Delete closes them without making a clip and leaves the text as it was.
  - Scratch guides by what is true at the moment, with `ScratchClipsGuidanceStore` for the four things it remembers. The empty page shows a placeholder until the person has a clip (`ClipStore.clips` is empty). Until Add has saved a page as a clip once, a line under the pickers says what saving does. When a new clip is kept, by Add's Save or by the clip editor closing on a new clip that is stored (`ClipEditorView`'s `onKeepNewClip`, `ClipStore.hasSaved(_:)`), the Clip saved card (`ClipSavedCard`) can take the pickers' place above the text, as `ScratchClipsGuidanceStore.showsClipSavedCard(offeringToolbarSetup:)` decides: while Clips is off the keyboard toolbar it shows with Add to Toolbar after every new clip, until Close is tapped on one; while Clips is on the toolbar it shows how to use the clip from the keyboard, only if the card never showed on this device. A clip from sync, an edit, a failed save, or a draft never shows it. The card goes on Close, Add to Toolbar, a new Add, Clips reaching the toolbar while the card offers it, or Scratch closing.
  - Add to Toolbar on the card and Add Clips to Your Keyboard in the drawer, after the drawer has closed, push a guided Toolbar screen onto Scratch's stack with the keyboard put away. While it shows, the cover takes the dark appearance whatever the page's theme, and Back restores the theme's.
- KeyVox Clips in the app (`Views/Clips/`): the Clips drawer (`ClipsDrawer`) opens from Scratch's drawer button with New Clip pinned above the shared filters and list, and under New Clip, whenever Clips is off the keyboard toolbar, Add Clips to Your Keyboard (`AddClipsToKeyboardButton`, also the introduction's setup action). Results keep the starred clips and Scratch in saved order followed by unstarred clips, the most recently unstarred first, then the ones never unstarred, newest first. The divider appears only when both sections have results. The clips are shown by the keyboard's own Clips drawer view (`ClipsDrawerGrid` hosts `KeyboardClipsDrawerView`), so they sit in the same slots, columns, and order as on the keyboard, filter, grow, reorder when unfiltered, and scroll as it does (see Keyboard Clips Drawer Rules), and are drawn as the keyboard's tiles in the keyboard theme the user chose. Each clip shows its star at its trailing edge, which stars or unstars it; a clip that is starred or unstarred keeps its tile, which moves to its place in the other group. Scratch's tile has no star and no Delete, and a tap on it closes the drawer back to Scratch. The drawer watches `ClipStore` and `ScratchStore` itself, because it is presented apart from Scratch (`PagePanelPresenter`), and the drawer view reconciles filters on each change. A swipe toward the leading side on any clip shows Delete (`KeyboardClipsDrawerView+Swipe`), which asks with the clip's delete confirmation before it deletes the clip; one clip shows Delete at a time, and VoiceOver offers Delete, and starring or unstarring, as actions. The drawer owns that confirmation, since the drawer is presented over Scratch. New Clip, and a tap on a clip, close the drawer and then open the clip editor (`ClipEditorView`) as a sheet over Scratch, leaving the Scratch text untouched, with the keyboard up. The editor picks the shape from the `ClipShape` cases and the color from the `ClipColor` cases (`ClipPickerSelectionStyle` marks the chosen ones), edits the text in a `PageTextEditor`, saves typing once it pauses and a shape or color as it is picked, saves what is left unsaved when it goes away, keeps a new clip only once it has text and deletes a new clip that is empty again when the editor goes away, and deletes the clip after its own confirmation, except a blank new clip, which Delete closes at once with no confirmation. Clip colors come from `ClipColor.systemColor`, shared with the keyboard, in the appearance `ClipColorAppearance` gives every Clips surface in the app, and a clip row's measurements and lift come from `ClipRowLook`, shared with the keyboard's Clips drawer.
- Scratch and Clips are stored in the KeyVox database from `Packages/KeyVoxSync`, which also syncs it with iCloud. `AppDatabase` is the app's one handle on it, shared by `ScratchStore` and `ClipStore`: it opens `KeyVoxData.sqlite` in `group.com.cueit.keyvox` the first time a store loads, which is when the app first comes to the front, and starts `ICloudSync` then. The app always reads and writes through the plain main container (`KeyVoxDatabase`), and iCloud sync runs in a separate `NSPersistentCloudKitContainer` on the same file, started while the network is reachable and torn down when it drops, on its own queue. Why: when the app's own context sits on an `NSPersistentCloudKitContainer`, sync work shares its store coordinator, so the main thread blocks behind it and the app works poorly offline. Changes pass between the two containers through persistent history: the main container merges each transaction another writer saved as a remote save (`NSManagedObjectContext.mergeChanges(fromRemoteContextSave:into:)`), which also refreshes its cached copy of each changed row, only while it has no unsaved edits, and saves the token of the last one beside the database; a merged delete is not left unsaved in the context, so later changes keep merging and it is not saved, or uploaded, a second time; the merge is complete when it returns, so the token is saved with no delay. The main container signs its saves with a transaction author that is new each time the database opens, so when nothing but its own saves is new it merges nothing and only the token moves on; an unsigned save, or one from an earlier run, counts as another writer's. The database uses the object-trump merge policy and purges history older than 30 days on open. The layout (`KeyVoxData.xcdatamodeld`, layout version 1) is versioned from its first version, its entity and field names are permanent iCloud names, every field is optional or has a default, `starredPosition` on `Clip` and `Scratch` holds the place in the starred order, no entity has uniqueness constraints, and clip text and Scratch text are stored encrypted. Every record stores the layout version it was last written with, and the app reads only records at or below its own (`ScratchRecord.fetchRequest()` and `ClipRecord.fetchRequest()`), so an older app never sees, and so never overwrites, a record a newer app wrote. Debug builds push the whole layout to the iCloud Development environment with `initializeCloudKitSchema` whenever the layout changes; the schema is deployed to Production from the CloudKit Console before release. Users turn sync off for KeyVox in iOS Settings; the app has no sync setting of its own. Sync logs to the unified log under the subsystem `com.cueit.keyvox.sync`: the iCloud account status at start and on each change, network changes, the sync container starting and stopping, each setup, import, and export iCloud reports with its outcome, how many history transactions each merge brings in, and failures.
- `ScratchStore` writes text and modification time as edits arrive, saves typing once it pauses (`TypingPauseSave`, half a second) and Clear and Add right away, and reads the newest Scratch. Closing Scratch and the app leaving the front save any typing not yet saved. Two devices can each create a Scratch before they first sync, so after each merge, its own saves included (`KeyVoxDatabase.changesMerged`), it keeps only the newest Scratch, ties broken by its starred position and then its text, so every device keeps the same one; one equal to it on all three is kept too. It also keeps Scratch's place in the starred order, which `ClipStore` sets; a Scratch not stored yet is created for it with no text and the oldest modification time, so a Scratch from another device wins over it.
- `ClipStore` shares the same database and loads every clip, newest first, and orders the unstarred clips by when each was last unstarred (`unstarredAt`, saved on the clip as it is unstarred), the most recently unstarred first, then the ones never unstarred, newest first. It creates, edits, deletes, stars, unstars, and reorders clips, saving a clip's typed text once typing pauses (`TypingPauseSave`) and every other change right away, with any typing not yet saved, publishing the clips as it saves, and reloading only after another writer's changes are merged (`KeyVoxDatabase.otherWritersChangesMerged`). When it loads again, as on each return to the app, or saves with nothing changed, it does not rebuild the published lists. They count as unchanged only once they were published with no edit left unsaved, since saving an edit can also bring in what another writer stored for the same clip. The rules come from `Packages/KeyVoxClips`: a new clip's shape and color from `ClipLookAssigner`, and starring, unstarring, deleting, and reordering from `StarredClipOrder`, whose order is saved as each starred clip's starred position and cleared on every other clip, and Scratch's place on Scratch through `ScratchStore`, which it loads first. Scratch sits after the starred clips until it, or a starred clip past it, is moved, then keeps its place as clips are unstarred, deleted, or reordered; a newly starred clip goes at the end of the starred clips, just before Scratch when Scratch is last. Two devices reordering offline can give two starred clips the same position; clips that share one are ordered by their identifiers, so every device shows the same order. When a clip's shape is missing or unknown, the app and keyboard show a circle and keep the clip in its usual place. Editing the text or color leaves the stored shape unchanged. Choosing a different shape replaces it. A clip with a missing or unknown color stays hidden, and changes to other clips leave its starred position untouched. A clip that is not stored yet is created only once it has text, and is created starred at the end of the starred clips, whether it comes from Add on the Scratch page or from New Clip in the Clips drawer. An order the keyboard's Clips drawer left for the starred clips and Scratch (`KeyVoxIPCBridge.consumePendingStarredClipOrder()`) is saved through `StarredClipOrder.arranged(as:)` when the store loads, when it is asked to load again, and when the keyboard's `starredClipOrderChanged` notification arrives; clips the keyboard's order does not name keep their order after the ones it names, and identifiers that are no longer starred are left out.
- `ClipsKeyboardHandoff` keeps `Clips/starred-clips.json` current for the keyboard: it watches `ClipStore` and `ScratchStore` and writes the snapshot through `KeyVoxIPCBridge` whenever the saved starred clips, their order, a starred clip's text, shape, or color, or Scratch's saved text (`ScratchStore.savedText`) change, a remote merge included, skipping a snapshot equal to the last one it wrote. Both stores load each time the app comes to the front (`handleAppDidBecomeActive()`), so the file is written, and an order the keyboard left is saved, without the user opening Scratch.
- `SpeakReaderView`: the full-screen reader for a Speak transcript under `Views/SpeakReader/`, presented from the Speak card's Full Screen button as a full-screen cover and closed again when no transcript is left. Built on the shared `Views/Page/` layer (`pageToolbar`, `PageLookPanel`, `PageLayout`, and `PageLookStore`), it supplies `SpeakReaderDockButton` and `SpeakReaderCopyButton` as leading toolbar items, renders the read-only selectable transcript in `SpeakReaderPage`, and shows Speak's own transport button, playback row, and preparation progress in `SpeakReaderDock`, handed to it by `HomeTabView` so the card and the dock show the same controls; the dock centers the status line that the card leads. `SpeakReaderPage` is an ordinary scroll view (`AppTintedScrollView`) under the toolbar: the system insets its text below the toolbar and lets it scroll on under the toolbar and the status bar, and the page's edge mask reaches above the scroll view by the top safe area inset, so that text is not clipped at the toolbar and fades out toward the top of the screen. On iOS 27 the toolbar keeps its place while the page scrolls (`toolbarMinimizationBehavior(.never)`). The dock button hides and shows the dock and nothing else: playback goes on, the dock slides away as the page takes its room and gives it back when the dock returns, and `SpeakReaderDockVisibility` is saved and synced in `PageLookStore`, so the reader opens with the dock as the user last left it. The dock and the look panel keep the app's dark card look on every theme; a light theme changes only the page, the toolbar buttons' color, and, through the reader's preferred color scheme, the status bar content and the navigation bar's own appearance, which has no background on any theme. A transcript from another request starts the page from its top.
- `LogoBarView`: the trademark-protected app logo. SwiftUI draws its circle once, and `LogoRippleBarsView` in the same file draws the bars as layers whose ripple is a repeating Core Animation, so the app does no work per frame. The ripple runs only while the bars are in a window on a page that has appeared, their scene is in the foreground, nothing covers them, and no finger is scrolling; otherwise it is removed, the bars hold the phase they stopped at, and it later continues from there. Bar edges round to whole pixels as SwiftUI's own shapes do
- `CopyFeedbackController`: shared app-scoped interaction helper for pasteboard writes, success haptics, copied-state timing, and reset behavior used by multiple UI surfaces without forcing a shared button component
- `PlaybackVoicePickerMenu`: reusable installed-voice menu surface used by the hidden Home copied-text playback shortcut
- `InlineWarningRules`: pure shared visibility rules under `App/Presentation/` for Wi-Fi caution rows across onboarding, KeyVox Speak setup, Home copied-text playback, and Settings install flows
- `KeyVoxSpeakIntroController`: post-onboarding feature-introduction owner that waits until onboarding is complete, delays presentation until a later eligible app open, and suppresses the intro after real KeyVox Speak usage; it also presents the one-time faster-Speak sheet (faster page, then the Speak Anywhere steps) to people who already have the shared Speak engine installed, the one-time Speak re-invite (faster page, Scene A for people who never used Speak, setup page, then the Speak Anywhere steps) to people who saw the intro and still do not have Speak set up four weeks after first opening KeyVox, the one-time paste sheet the next time KeyVox opens after iOS first asks to paste during a Speak read, and either intro on every launch when its development flag asks for it
- `ScratchClipsIntroController` and `ScratchClipsGuidanceStore` (`App/ScratchClips/`): when the Scratch and Clips introduction shows, and the four things remembered about Scratch and Clips guidance (see Existing-User Introduction Contract)
- Scratch and Clips introduction surface (`Views/ScratchClipsIntro/`): `ScratchClipsIntroSheetView`, its one page `ScratchClipsIntroSceneView`, whose parts arrive in turn as the first KeyVox Vibes page's do and all at once with Reduce Motion, and whose marks shrink before the page scrolls where it is short, and `ScratchClipsIntroCopy`. Guidance that names Scratch's Add button shows its plus symbol on screen and gives VoiceOver the button's name (`ClipsCopy.addSymbol`, `ClipsCopy.addClip`)
- `TTSPreviewPlayer`: shared bundled-preview playback owner used by both Settings voice previews and the KeyVox Speak intro demo clip
- `KeyVoxSpeak` presentation surface: shared intro-and-unlock sheet content under `Views/KeyVoxSpeak/`, including the shared sheet shell, scene A/B/C files, the faster and paste scene files, the Speak Anywhere step scenes and their bottom-button handling, the extracted `KeyVoxSpeakInstallCardView`, the post-onboarding intro wrapper, and the unlock wrapper; the pure `KeyVoxSpeakFlowRules` resolver now lives under `App/Presentation/` so scene selection and fallback behavior stay separate from component rendering
- `DownloadConfirmation`: shared non-destructive confirmation overlay for user-started model and voice downloads; app-shell surfaces route through `MainTabView`, while KeyVox Speak and KeyVox Vibes sheets own sheet-level instances so pinned CTA controls are covered
- `ModelDownloaderCardView`: compact reusable model-download card for portable install surfaces, with a full-width action button at the bottom, optional subtitle, status row, right-aligned progress percentage, progress bar, and error text
- `AppUpdatePrompt`: shared custom update overlay presented from `AppRootView` so optional and forced update prompts match the app modal style and cover the mounted app shell instead of using the native system alert
- `ThirdPartyNoticesView`: shared legal-notices sheet that renders the bundled repo-root `THIRD_PARTY_NOTICES.md` markdown with app-owned styling and explicit close-only dismissal
- `DictionaryTabView`: dictionary browsing/editing
- `StyleTabView`: dictation style toggles
- `SettingsTabView`: top-level settings composition with the Dictation, Keyboard, and KeyVox Speak rows, the KeyVox Vibes AI card, and the About sections, plus third-party notices presentation and the single navigation destination for its pushed screens, which hides the tab bar on every pushed Settings screen; a dictation-model section request from `AppTabRouter` opens the Dictation screen with its model card expanded
- `SettingsTabView+General`: the Dictation, Keyboard, and KeyVox Speak rows that open their settings screens
- `SettingsDestination`: the Dictation, Keyboard, keyboard Languages, keyboard Toolbar, and KeyVox Speak screens the Settings tab pushes onto its navigation stack
- `DictationSettingsView`: the Dictation settings screen with the Dictation Timeout, Live Activities, and Dictation Shortcut setup-guide card, the dictation model card, and the built-in microphone preference; it owns the full-screen Dictation Shortcut reference-guide and language-picker presentations, and its copy lives in `DictationSettingsCopy`
- `KeyboardSettingsView`: the Keyboard settings screen, with keyboard haptics (hidden on iPad) and the keyboard typing toggles, the Languages row that opens `KeyboardLanguagesSettingsView`, the Toolbar card (`KeyboardToolbarCard`) that opens `KeyboardToolbarScreen`, Classic Theme, Split Keyboard (above Compact Keys, shown only on a device with a hinge, as `AppHingePresence` reports, with a description of spreading two fingers on the keys to split them and pinching to join them, and, under a thin divider, the Left-Handed Number Pad toggle), Compact Keys, Open on 123, and Reset Learned Words, which with several typing languages opens a menu of them and All Languages; its copy lives in `KeyboardSettingsCopy`
- `KeyboardToolbarCard`: the Toolbar card of Keyboard settings, built like the Languages row, with a New capsule after its title while the current update adds a button this device has not shown that is off the toolbar (see Toolbar Screen), and `KeyboardToolbarMiniature` under its description: a strip of key shapes and the microphone in its chosen style (large circle, small circle, or rounded square) with its microphone glyph showing the user's current toolbar in the keyboard's theme and the phone's appearance, hidden from VoiceOver
- `KeyboardToolbarScreen`: the Toolbar screen (see Toolbar Screen)
- `KeyboardLanguagesSettingsView`: the keyboard's Languages settings screen, showing `KeyboardLanguagesSettingsContent`, which is shared with the onboarding keyboard language step and holds the Languages card (`KeyboardLanguagesCard`), which shows its value and description through `SettingsValueRow`, and the Layout card (`KeyboardLayoutsCard`), which shows the one language's layout through `SettingsValueRow` or, with several languages, a title and description through `SettingsRow`, with, while more than one language is selected, the language switch video (`KeyboardLanguageSwitchVideo`) above the cards and the centered warning line saying how to switch (`InlineWarningRow`) below them; it owns the full-screen keyboard language list presentation, and its copy lives in `KeyboardLanguagesSettingsCopy`
- `DictationSettingsView+Model`: release-facing `Dictation Model` section for provider selection, per-model install actions, uninstalled model size display, and the attached language section driven by the shared Whisper catalog or Parakeet Auto Detect guidance
- `KeyVoxSpeakSettingsView`: the KeyVox Speak settings screen with the card holding the Speak Timeout and the Speak Anywhere setup row, and the Speak Voice card; it owns the full-screen Speak Anywhere setup presentation and the full-screen voices screen, and its copy lives in `KeyVoxSpeakSettingsCopy`
- `KeyVoxSpeakSettingsView+Voices`: the `Speak Voice` card showing the voice in use, with the button that opens the voices screen and the `KeyVox Speak Unlimited` unlock row beneath
- `SpeakVoicesScreen`: the full-screen KeyVox Speak voices screen under `Views/SpeakVoices/`, with the engine's card (`SpeakVoicesEngineCard`), the installed voices and the choice of the voice in use (`SpeakVoicesInstalledSection`), and the voices that can be added with their progress rings (`SpeakVoicesAddSection`); it owns its own download and delete confirmations, with voice deletion copy in `SpeakVoicesDeletionConfirmation` and general screen copy in `SpeakVoicesCopy`
- `SettingsTabView+VibesAI`: release-facing `KeyVox Vibes AI` section for local rewrite model install state, confirmed download/delete actions, repair, progress, and animated progress collapse
- `SettingsTabView+About`: rate-and-review, GitHub support, restore-purchases, version footer, and third-party notices launcher extracted from the settings root view
- `ReturnToHostView`: one-time host-return guidance after a cold keyboard launch, with a top-right dismiss affordance that returns the app to Home while preserving the containing app as the route/session owner
- `ReturnToHostAdaptiveLayout`: layout choice for the screen above, judged from the whole display: text beside the video on a display wider than it is tall, with the visible gap centered on the fold the system reports or else the middle of the display; on a squat display the usual layout only while the video fits at full size, otherwise a tighter layout; the usual layout everywhere else
- on iPad, `appReadableWidth` centers scroll screens, onboarding, the Dictation Shortcut guide, and the Dictionary list in a column no wider than `AppTheme.readableContentWidth`
- `appSheetBottomPadding` leaves space under the bottom buttons of the KeyVox Speak, KeyVox Vibes, and Scratch and Clips introduction sheets where no home indicator space sits below them: on iPad, and on an iPhone with a Home button (`AppHomeIndicatorPresence`)
- onboarding screens: welcome, searchable language selection, model/microphone setup, the guided Dictation Shortcut and Action Button flow, keyboard languages, keyboard enablement, and keyboard tour
- `DictationShortcutSetupBrowsingView`: shared freely swipeable existing-user introduction and Settings reference presentation for the same device-specific guide pages
- `ShortcutSetupPagerView`, `ShortcutSetupPagingView`, and `ShortcutSetupVideoPageView`: the swipeable guide shell (pages above their action slot, page dots, optional close), its unclipped pager, which the Speak sheet also pages through, and the video page layout, shared by the dictation shortcut guide and the Speak Anywhere steps
- `SpeakAnywhereSetup` presentation surface: the Speak Anywhere steps under `Views/SpeakAnywhereSetup/`, with the page model, the per-page view, the Try It page, the settings cover, and the steps' button and alert copy; the pure `SpeakAnywhereSetupFlowRules` live under `App/Presentation/`
- `SpeakMarkView` and `SpeakMarkVoiceView`: the Speak mark under `Views/Components/SpeakMark/`, drawn as a still speaker and a wave, and the mark easing into following a voice and easing back to rest when it stops
- `AppPageIndicator`: shared page position control with optional one-step navigation or direct page selection (tapping a dot jumps to its page) and VoiceOver adjustable behavior

`AppHaptics` is the app-owned feedback bridge for these surfaces, while `AppHapticsDecisions` keeps the trigger rules deterministic and testable.

Views may surface manager state, but runtime ownership stays in the managers and services.

## Testing and Quality Gates

- Do not treat the absence of an iOS simulator run as proof that a runtime contract changed safely.
- Prefer deterministic store/manager/probe tests for app-owned state and manual device validation for cross-process behavior.

### iOS-Focused Test Coverage

- onboarding store persistence and routing state
- Dictation Shortcut existing-user intro eligibility, delay, cancellation, and handled-state behavior
- onboarding keyboard access probe behavior
- onboarding keyboard-tour state transitions
- onboarding microphone permission refresh behavior
- onboarding setup-state gating
- app haptics decision rules
- shared path construction
- settings persistence
- keyboard typing-language selection: saved order, languages not bundled, saved layouts, the fallback language, and the language the keyboard opens in when the last one used was removed
- Compact Keys availability, active-mode resolution, row selection, hold cancellation, and explicit mode heights
- iCloud sync coordination
- weekly stats storage and merge behavior
- Live Activity coordination
- background shortcut dictation coordination and Live Activity preparation
- the Speak Anywhere shortcut: text playing without the app, handing a run to the app without text or when a new Speak cannot start yet, a run made while another command is still starting reported busy, the request's own error reported, a replay of the same text counted as played, and another request's playback not taken for the new one, runs that played without the app and runs handed to the app that it then played counted as played, and a run the app never plays left uncounted
- Speak starts and the Home tab: a Speak Anywhere run, with or without text, leaving the tab alone while a Speak Anywhere setup shows, showing Home when none does, and other Speak starts still showing Home
- the Speak Anywhere steps: the pages each device shows and their order, the steps' place in the full Speak intro, the faster-Speak sheet, and the re-invite, which leave the paste page out, help presentations left without them, each step's button in the sheets and in the settings cover, the setup actions and their errors, and the video pages matching the dictation guide's sizes
- the forced Speak intro and forced faster-Speak sheet presentations and the launch flag that asks for the faster one
- the Speak re-invite: each variant's pages, opening on the faster page, the audience settled at launch so people who had KeyVox under four weeks and new installs never get it, setting up Speak keeping it away, shown once, and the launch flags that force each variant
- the one-time paste sheet: due only after KeyVox goes to the background following a Speak read iOS asked to paste for, held back while onboarding or the return-to-host screen shows, left open when Speak starts, shown once; and `SpeakClipboardReader` reporting only reads the paste pop-up held, never a read of text copied in another app that returns without it, and telling text copied in another app, before launch included, after a relaunch, and with a read that comes before the activation, from text copied in KeyVox, before a relaunch included, or a clipboard without text
- Speak playback loudness: silence, full level, the window measured, and positions outside the audio
- model manager validation and repair behavior
- Speak install Retry: an unfinished download continued, a failed installation or a changed catalog starting from scratch with the installed voices left alone, and a damaged continued download replaced once
- KeyVox Vibes intro scheduling, access matrix semantics, and purchase/trial behavior
- the Scratch and Clips introduction: showing once a visit settles, waiting on the launch and the update check, visits passed over for a route, a tab change, or something else going on, closing for a later visit, retiring on Close or when Scratch opens, and holding the later introductions
- the Toolbar screen's guided add: a full toolbar waiting through every tap that is not a replaceable button, Cancel and leaving the screen, an empty space taking the button, and layouts arriving from another device
- PocketTTS engine runtime preparation, unload, and prepared-runtime compute-mode behavior
- TTS manager engine-unload behavior on replayable completion, explicit stop, and playback error, and for paused playback: scheduled once its audio is all generated, cancelled when playback runs again, kept by a pause that calls a waiting resume off, following a Speak Timeout change, and a resume still playing after the unload
- TTS manager requesting background continuation before the voice and the stream of a request that starts while the app is not active, and not for one that starts in the app
- TTS manager Speak AU prewarm on activation, its release on the Speak Timeout, its skip for the `Immediately` timeout, and nothing loaded in the app when the extension cannot prepare
- the PocketTTS engine replacing a runtime that fell back for the next request
- the Speak AU runtime: preparing and starting a request in a new extension process when the connected one is gone, preparing again in a new one when the process goes away while preparing, unavailable when a new one cannot start, and a request cut off partway not started again
- the Speak AU fallback runtime: preparing on the extension, falling back when it cannot prepare or start a request, passing the compute mode on to a later fallback, resuming a cut-off request from its unfinished chunk without its audio that already went out, still ending a cut chunk whose audio all went out, ending a request cut after its last chunk, reporting the background speed loss once, outliving the engine letting go of its runtime, and prewarming only the extension
- Speak AU frame coding: chunk compute surviving the message channel, and frames without it
- the compute runway: the runway's longest wait and shortfall, a buffer that never runs dry in simulated synthesis timelines, playback always starting and becoming safe to leave, a start that does not come later as the text gets longer, frames without compute waiting for the whole stream, the in-app rules left unchanged, and playback no longer counting as safe to leave once the synthesis loses its background speed
- Speak audio session order with a session whose activations and deactivations land late: a stop during a playback's or a replay's setup leaving the session off, a newer playback or replay never silenced by an older start's deactivations, an older start's setup failure leaving the newer one alone, a stop before a paused hand-off keeping dictation's session, and a stop while a resume's engine restart waits calling the resume off
- Home copied-text playback preparation presentation policy
- stop-time capture processing
- keyboard dictation controller behavior, including starting, stopping, cancelling, and falling back from a dictation made in the keyboard
- keyboard deterministic dictation formatting and latest-insertion change behavior
- keyboard interaction haptics
- keyboard controller presentation teardown and rebuild behavior
- keyboard text input helpers
- keyboard letter-case shift and caps-lock state
- keyboard held-delete word deletion
- keyboard typing-memory reset, per typing language and for every language, and an existing English memory file loading unchanged
- keyboard emoji category memory and styles, grid, search, and picker geometry, search keys, and drawability
- keyboard cursor-trackpad support
- the space-bar swipe that switches typing languages: the travel it needs from the space bar's width, a hold followed by a small move, and when the trackpad takes the finger instead
- the key flip's wave: the order it reaches keys in either direction, the lag of lower rows, and every key lying flat by its end; the language switch keeping its pace, the split's wave spreading from where the finger began and turning the keys the way it moved within the allowed lean, and the Reduce Motion fade changing the keys' places while the keyboard shows empty
- the split keyboard's geometry against the system's measured key frames (`KeyboardSplitMeasuredFrames`): every measured letter layout, the number and symbol pages, the bottom row for every kind of field, with and without the globe, the toolbar's slots, and the number pad's width; every row of every page laying out within the grid joined and split, a joined page that may split laying out as one that never splits, and splitting only on an open foldable in landscape while the setting is on
- the split gesture: spreading and pinching, thumbs typing over each other, fingers moving the same way or up and down, fingers starting one above the other, each half's finger and drag, a finger joining one already holding a key, a third finger, the landing window, and nothing watched after the gesture until every finger lifts
- keyboard letter layout names: a name for every bundled layout, no name shared, and the identifier for a layout without one
- the short code shown for a typing language and stepping through the selected languages
- transcription manager lifecycle, typed shortcut command outcomes, immediate microphone-release retry and timeout fallback, and interruption handling

### Typing Regression Check

A change to typing prediction, correction, completion, or the typing session is verified by the typing regression check in `KeyVoxPredictiveKeyboard`'s package tests, not by `Tools/KeyVoxTypingHarness` plans. The harness's large plans (`compare`, `evaluate`) measure accuracy when a model or ranker is trained or retuned; they are not how a change is shown to leave typing as it was.

- every bundled typing language keeps a small fixed set of typing cases in `Packages/KeyVoxPredictiveKeyboard/Tests/KeyVoxPredictiveKeyboardTests/Fixtures/typing_regression/<language>/`: `cases.jsonl`, one sentence a line with the letters a finger taps for each word, where each tap lands (an offset from its key's center in key pitches, drawn with seeded noise so typos get corrected, pinned to three decimals), and the moments its suggestion bar is recorded; and `expected.jsonl`, line for line, the text typing each case left and each of those bars as its leading, primary, and trailing slots in order, an empty slot written as empty, with its emoji
- `TypingRegressionTests` types every case through `PredictiveTypingSession` with `KeyVoxTypingSimulation`'s `SessionTyper`, as the harness's `compare` types a plan: on the KeyVox letter page in the language's default layout (`KeyboardLayoutModel`), its letter keys' and space bar's frames handed to the engine as the keyboard hands them, a letter only a key's held popup offers picked from it exactly, the character the language's accent key shows tapped on the accent key, which types what it shows there, and a character no key of the letter page types, such as a sentence opening mark, typed as from a symbol page, with the shipping parameters, contested-tap policy, and no words of the user's, suggestions asked after every key and space tapped after every word; the text and every recorded bar must match exactly, and a failure names the language, the case and its sentence, and the word or bar that changed
- the languages come from `TypingLanguageCatalog.bundled()`, never from a list: a bundled language without cases fails the check, and so do cases for a language the package does not bundle
- the cases are built by `KeyVoxTypingHarness regression-cases` from the language's Tatoeba sentences, which its typing data is already built from and `THIRD_PARTY_NOTICES.md` credits: 30 sentences of 3 to 8 words, every word one the language's dictionary offers or, for a word holding a letter no key types, one the sentence writes in lowercase; a quarter with such a letter, typed with the accent key where the key shows its mark after the letters before it, otherwise as its plain letter for autocorrection to restore, and a quarter with an apostrophe, typed on the accent key where the key shows the apostrophe and otherwise left for autocorrection, as an elided word is typed on French's layouts, where the sentences have enough, a letter with neither a key nor a plain letter on one picked from the popup that offers it; the rest swapped, where the sentences have them, until a quarter hold a letter with marks on a key of its own, such as Spanish's, and a quarter open with one of the language's sentence opening marks, shared between its marks and typed before the first word; finger noise 0.3 key pitches; and the bar recorded after the space before one word other than the first, and partway through up to two words of three letters or more, either of which may be that word. The cases are read before they are kept, and the seed is changed until every sentence is fit to keep; every language's are seed 2. A regional variant gets its own cases from its parent's sentences on its own layout: Latin American Spanish's are Spanish's, and Canadian French's are France's sentences and taps on QWERTY-Accents
- the package builds its bundled LatinIME native target optimized (`-O2`) in debug builds as well as release, so the check types every language in seconds under `swift test`, four times faster than unoptimized
- a change meant to change typing records new outcomes with `KEYVOX_RECORD_TYPING_REGRESSION=1`, and the diff of `expected.jsonl`, one line per case, is the review of what the change did; the cases stay as they are

```bash
cd Packages/KeyVoxPredictiveKeyboard
swift test --scratch-path /tmp/keyvox-predictive-keyboard-test-clean --filter TypingRegressionTests
KEYVOX_RECORD_TYPING_REGRESSION=1 swift test --scratch-path /tmp/keyvox-predictive-keyboard-test-clean --filter TypingRegressionTests
```

Building a language's cases, from its sentence text one sentence a line (the third column of the language's Tatoeba sentences: for English, those at the cutoff `Tools/KeyVoxTypingModels/sources.py` pins, `<data-dir>/sources/tatoeba/eng_sentences_at_cutoff.tsv.bz2`; for German, Spanish, and French, `deu_sentences.tsv.bz2`, `spa_sentences.tsv.bz2`, and `fra_sentences.tsv.bz2` at the SHA-256 `Tools/KeyVoxLanguageModel/languages.py` pins, in a language build's `sources/tatoeba`), then recording their outcomes:

```bash
cd Tools/KeyVoxTypingHarness
swift run -c release --scratch-path /tmp/keyvox-typing-harness KeyVoxTypingHarness regression-cases \
  --language <id> --corpus <sentences.txt> --seed <value> \
  --fixtures ../../Packages/KeyVoxPredictiveKeyboard/Tests/KeyVoxPredictiveKeyboardTests/Fixtures/typing_regression
```

### Integration-Only Exclusions

- actual microphone hardware routing and Bluetooth behavior
- real host-app text insertion across third-party apps
- keyboard-extension wake timing under device memory pressure
- exact process relaunch timing between extension and containing app
- the keyboard's web view microphone capture, hosting the Transcription AU extension, and that extension's process lifetime
- hosting the Speak AU extension, its synthesis while the app is in the background, and that extension's process lifetime
- App Store review behavior around extension-to-app launch UX
- widget rendering differences across iOS releases

Those remain device, integration, or manual-test territory by design.

## Contributor Notes

- Keep the app-extension contract centralized in `KeyVoxIPCBridge`; do not hand-roll duplicate keys, timestamps, or notification names elsewhere.
- Keep onboarding state separate from app settings and keyboard runtime state.
- Keep session rules explicit. If idle timeout, watchdog thresholds, or warm-session behavior change, update this document and the keyboard assumptions together.
- Keep model integrity checks strict. Accepting partial installs creates hard-to-debug runtime failures.
- Prefer injectable seams for time, storage, downloads, permissions, and services, following the existing onboarding, model, and transcription manager patterns.
- When `KeyVoxCore` behavior changes, update this document only if the iOS runtime contract or target boundaries change as well.
- When `KeyVoxTextComposition` changes its context contract or insertion-facing policy, update the keyboard insertion section and `CODEMAP.md` without moving document-proxy ownership into the package.
- When `KeyVoxStyleRewrite` changes style identifiers, artifact fields, fallback policy, prewarm lifecycle, or transform metadata consumed by iOS, update this document and `CODEMAP.md`.
- When `KeyVoxPredictiveKeyboard` or `KeyVoxEmoji` changes a host-facing contract such as `TextEdit`, the typing session's calls, the typing-memory file, or bundled-data loading, update the keyboard typing or emoji sections and `CODEMAP.md` without moving document-proxy, threading, or App Group storage ownership into the packages.

## Change Tracking

- `ENGINEERING.md` tracks stable iOS architecture, onboarding rules, IPC contracts, lifecycle rules, and operational/testing policy.
- `CODEMAP.md` tracks folder and area ownership and major system placement.
- These two docs are the maintained iOS source of truth in this repo today.
