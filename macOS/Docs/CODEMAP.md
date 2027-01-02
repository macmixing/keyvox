# KeyVox Code Map
**Last Updated: 2026-10-28**

## Project Overview

KeyVox is a macOS menu bar dictation app that records speech while a trigger key is held, transcribes locally with Whisper or Parakeet, and inserts text into the focused app. The default trigger is **Right Option (⌥)**.

## Architecture

- **App**: app entry point, window lifecycle, shared settings/defaults ownership, and macOS-side iCloud sync wiring
- **Core**: state machine, audio pipeline, keyboard monitoring, overlay orchestration, model management, provider-aware host integration, paste/update host integration
- **Packages/KeyVoxCore**: shared dictation engine (transcription pipeline, provider-specific voice-activity use, deterministic paragraph/list state and variant handling, dictionary matching, normalization, lists, shared audio-file loading, and packaged file-type resources)
- **Packages/KeyVoxLinguistics**: `KeyVoxPronunciation` for the English lexicon and phonetic encoding, shared linguistic provider contracts, native and portable analyzers, health evaluation, normalized language matching, and lazy fallback routing
- **Packages/KeyVoxModels**: shared model artifact identity and streaming SHA-256 verification used by host-owned installers
- **Packages/KeyVoxState**: shared observable-state boundary; Apple builds preserve Combine's `Published` and `ObservableObject` behavior
- **Packages/KeyVoxPromotions**: campaign manifest loading, eligibility, selection, persistence, and published campaign state
- **Packages/KeyVoxVoiceActivity**: shared Silero model, detector API, configuration, and speech-runtime bridge used by both dictation providers, plus the live detector behind the recording indicator
- **Packages/KeyVoxTextComposition**: platform-neutral policy for joining finalized dictation to existing editor text, including leading capitalization, leading spacing, quotation-mark context, sentence boundaries, adjacent terminal punctuation, and trailing separators
- **Core/Services**: reusable host integration services (paste/injection, update checking)
- **Views**: SwiftUI UI layer (menu, onboarding, settings, overlays, warnings, branded visuals)
- **Resources**: assets, entitlements, bundled fonts/icons, and the app's string catalogs (`Localizable.xcstrings`, `InfoPlist.xcstrings`)
- **Tools**: maintainer-only scripts (resource generation, dev helpers)
- **KeyVoxTests**: app unit tests for deterministic/runtime-safe logic
- **Packages**: local Swift packages for the shared engine, state publication, model metadata, promotions, linguistic analysis, voice activity, the `whisper.cpp` wrapper, Parakeet Core ML runtime, local rewrite inference, shared style rewrite contracts, text composition, and bundled Vibes LoRA adapters

## Contributor Notes

- Behavior and motion constants are kept file-local near their owning runtime logic to reduce maintenance confusion.
- Proprietary visual tuning remains in the excluded branded file `Views/Components/LogoBarView.swift`.
- Shared macOS app-window theme tokens now live in `Views/Components/MacAppTheme.swift`; use that file for reusable settings/onboarding/update/modal colors instead of repeating local window background stacks.
- Shared macOS typography, blur wrappers, and generic progress visuals now live in `Views/Components/UIComponents.swift`.
- `Views/StatusMenuView.swift` and `Views/Warnings/*` intentionally keep separate styling ownership and are not part of `MacAppTheme`.
- `Core/Overlay/OverlayTypes.swift` owns reusable fling-impact models; keep those neutral and non-branded rather than embedding them into physics or panel files.
- `Core/Services/UpdateFeedConfig.swift` owns the tracked GitHub feed plus the optional local override resolver; update-feed source selection should stay separate from prompt and install behavior.
- No shared constants module is required unless a value is truly reused across multiple domains.
- Unit tests intentionally focus on deterministic/runtime-safe behavior; hardware/global-input/UI-rendering remain integration scope.
- `CODEMAP.md` is the source of truth for high-level file ownership and where major systems live; `ENGINEERING.md` owns behavior contracts, pipeline order, and maintainer policy.

## Directory Index

This is a curated map of the repo layout (intentionally not an exhaustive inventory).

```text
KeyVox/
├── macOS/
│   ├── App/
│   │   ├── KeyVoxApp.swift
│   │   ├── MacRuntimeFlags.swift
│   │   ├── WindowManager+Updates.swift
│   │   ├── WindowManager+VibesIntro.swift
│   │   ├── WindowManager+FirstDictationOnboarding.swift
│   │   ├── WindowManager+AccessibilityGuide.swift
│   │   ├── AppSettingsStore.swift
│   │   ├── AppServiceRegistry.swift
│   │   ├── LoginItemController.swift
│   │   ├── DockIconVisibilityController.swift
│   │   ├── WeeklyWordStatsStore.swift
│   │   ├── UserDefaultsKeys.swift
│   │   ├── AccessibilityGuide/
│   │   └── iCloud/
│   ├── Core/
│   │   ├── KeyboardMonitor.swift
│   │   ├── AudioDeviceManager.swift
│   │   ├── Audio/
│   │   │   ├── AudioEngineInputCapture.swift
│   │   │   ├── AudioRecorder*.swift
│   │   │   └── MacSoundCuePlayer.swift
│   │   ├── Downloads/
│   │   │   └── ResumableFileDownload.swift
│   │   ├── ModelDownloader/
│   │   ├── Transcription/
│   │   │   ├── DictationDeliveryGate.swift
│   │   │   ├── SpeechModelIdleRelease.swift
│   │   │   ├── SpeechModelReadinessBinding.swift
│   │   │   └── TranscriptionManager*.swift
│   │   ├── DictationTriggerController.swift
│   │   ├── Vibes/
│   │   │   ├── MacLocalRewriteModelCatalog.swift
│   │   │   ├── MacLocalRewriteModelInstallManifest.swift
│   │   │   ├── MacLocalRewriteModelInstallState.swift
│   │   │   ├── MacLocalRewriteModelManager.swift
│   │   │   ├── MacLocalRewriteInferenceService.swift
│   │   │   ├── MacLocalStyleRewriteTextTransformer.swift
│   │   │   ├── MacVibesIntroController.swift
│   │   │   ├── MacVibesAccessMatrix.swift
│   │   │   ├── MacVibesCoordinator.swift
│   │   │   ├── MacVibesReadinessPrewarmer.swift
│   │   │   ├── MacDictationChangeController.swift
│   │   │   ├── MacDictationChangeController+Formatting.swift
│   │   │   ├── MacDictationChangeSession.swift
│   │   │   ├── MacDictationInsertionReplacing.swift
│   │   │   ├── MacDictationRenderedVariantKey.swift
│   │   │   ├── MacFormattingChangeOutcome.swift
│   │   │   ├── MacFormattingShortcutMonitor.swift
│   │   │   ├── MacFormattingShortcutStateMachine.swift
│   │   │   ├── MacFormattingTriggerActionController.swift
│   │   │   ├── MacTriggerTapClassifier.swift
│   │   │   └── MacVibesTriggerActionController.swift
│   │   ├── Services/
│   │   │   ├── AccessibilityAccessRequester.swift
│   │   │   ├── AccessibilityRecentRequests.swift
│   │   │   ├── AppProcessTerminator.swift
│   │   │   ├── Paste/
│   │   │   │   ├── Accessibility/
│   │   │   │   ├── Clipboard/
│   │   │   │   ├── Composition/
│   │   │   │   ├── Heuristics/
│   │   │   │   ├── MenuFallback/
│   │   │   │   ├── Pipeline/
│   │   │   │   └── PasteService.swift
│   │   │   ├── AppUpdateService.swift
│   │   │   ├── AppUpdateLogic.swift
│   │   │   ├── UpdateFeedConfig.swift
│   │   │   ├── UpdatePromptPresenting.swift
│   │   │   └── AppUpdate/
│   │   └── Overlay/
│   │       ├── OverlayManager.swift
│   │       ├── OverlayTypes.swift
│   │       └── AudioIndicatorDriver.swift
│   ├── Views/
│   │   ├── Components/
│   │   │   ├── AppActionButton.swift
│   │   │   ├── AppUpdateProgressBar.swift
│   │   │   ├── ApproximateDownloadSize.swift
│   │   │   ├── ConfirmDeletePromptView.swift
│   │   │   ├── DictionaryFloatingAddButton.swift
│   │   │   ├── LogoBarView.swift
│   │   │   ├── MacAppTheme.swift
│   │   │   ├── MacFormattingPillView.swift
│   │   │   ├── MenuPickerWidth.swift
│   │   │   ├── OverlayPillCompletionStroke.swift
│   │   │   ├── OverlayPillMetrics.swift
│   │   │   ├── OverlayPillOverlay.swift
│   │   │   ├── OverlayPillProcessingIcon.swift
│   │   │   ├── OverlayPillState.swift
│   │   │   ├── OverlayPillView.swift
│   │   │   ├── OverlayPresentationMetrics.swift
│   │   │   ├── SelectedVibeLabel.swift
│   │   │   ├── UIComponents.swift
│   │   │   ├── VibePillView.swift
│   │   │   ├── WaveBarsView.swift
│   │   │   ├── WindowDragGestureModifier.swift
│   │   │   ├── WindowVisibilityReader.swift
│   │   │   └── SettingsLastTranscriptionCard.swift
│   │   ├── StatusMenuView.swift
│   │   ├── Onboarding/
│   │   │   ├── OnboardingView.swift
│   │   │   ├── OnboardingWelcomeScreen.swift
│   │   │   ├── OnboardingLanguageScreen.swift
│   │   │   ├── OnboardingSetupScreen.swift
│   │   │   ├── OnboardingMicrophoneStepController.swift
│   │   │   └── OnboardingMicrophonePickerView.swift
│   │   ├── AccessibilityGuide/
│   │   ├── FirstDictation/
│   │   ├── RecordingOverlay.swift
│   │   ├── VibePillOverlay.swift
│   │   ├── UpdatePromptOverlay.swift
│   │   ├── VibesIntro/
│   │   ├── Updates/
│   │   ├── Settings/
│   │   │   ├── DictationLanguageSection.swift
│   │   │   ├── DictionaryEntryList.swift
│   │   │   ├── SettingsView+DictationModels.swift
│   │   │   ├── SettingsVibesCard.swift
│   │   │   ├── SettingsVibesAIInstallCard.swift
│   │   │   └── SettingsVibesExamplesSection.swift
│   │   └── Warnings/
│   ├── Resources/
│   ├── KeyVoxTests/
│   └── Docs/
│       ├── CODEMAP.md
│       └── ENGINEERING.md
├── Packages/
│   ├── KeyVoxCore/
│   │   └── Sources/KeyVoxCore/
│   │       ├── Transcription/
│   │       ├── Services/Parakeet/
│   │       ├── Services/Whisper/
│   │       ├── Services/SpeechModelLoadQueue.swift
│   │       ├── Language/
│   │       ├── Lists/
│   │       ├── Normalization/
│   │       ├── Support/
│   │       ├── Audio/
│   │       └── Resources/
│   │           ├── FileTypes/
│   │           └── Localizable.xcstrings
│   ├── KeyVoxTextComposition/
│   │   ├── Sources/KeyVoxTextComposition/
│   │   └── Tests/KeyVoxTextCompositionTests/
│   ├── KeyVoxLinguistics/
│   │   ├── Sources/KeyVoxLinguistics/
│   │   │   ├── AppleLinguisticAnalyzer.swift
│   │   │   ├── CapitalizedSpellings.swift
│   │   │   ├── FirstNames.swift
│   │   │   ├── HealthRoutingLinguisticAnalyzer.swift
│   │   │   ├── LinguisticAnalysisHealth.swift
│   │   │   ├── LinguisticAnalyzerFactory.swift
│   │   │   ├── NameTitles.swift
│   │   │   ├── NumberMeaning.swift
│   │   │   ├── PerceptronLinguisticAnalyzer.swift
│   │   │   ├── QuantityWords.swift
│   │   │   ├── RegionNames.swift
│   │   │   ├── RelativeDayNames.swift
│   │   │   └── WordNetLexicalDatabase.swift
│   │   ├── Sources/KeyVoxPronunciation/
│   │   │   ├── DictionaryNumericTokens.swift
│   │   │   ├── DictionaryTextNormalization.swift
│   │   │   ├── KeyVoxPronunciationResources.swift
│   │   │   ├── LetterSoundRules.swift
│   │   │   ├── Phoneme.swift
│   │   │   ├── PhonemeAlignment.swift
│   │   │   ├── PhonemeCosts.swift
│   │   │   ├── PhoneticEncoder.swift
│   │   │   ├── PronunciationLexicon.swift
│   │   │   ├── PronunciationLookup.swift
│   │   │   ├── PronunciationTable.swift
│   │   │   ├── PronunciationWordList.swift
│   │   │   ├── SoundAlikeIndex.swift
│   │   │   ├── SoundDifference.swift
│   │   │   ├── SpokenConsonants.swift
│   │   │   ├── WordEnding.swift
│   │   │   ├── WordPronouncer.swift
│   │   │   ├── WrittenWordParts.swift
│   │   │   └── Resources/Pronunciation/
│   │   ├── Tests/KeyVoxLinguisticsTests/
│   │   └── Tests/KeyVoxPronunciationTests/
│   ├── KeyVoxModels/
│   │   └── Sources/KeyVoxModels/
│   │       ├── ModelFileIntegrity.swift
│   │       ├── WhisperBaseModelArtifact.swift
│   │       └── WhisperEncoderArtifact.swift
│   ├── KeyVoxState/
│   │   └── Sources/KeyVoxState/
│   │       ├── StateChannel.swift
│   │       ├── StateUpdates.swift
│   │       └── StateValue.swift
│   ├── KeyVoxPromotions/
│   │   └── Sources/KeyVoxPromotions/
│   │       ├── PromotionCampaignValidator.swift
│   │       ├── PromotionCenter*.swift
│   │       ├── PromotionLossyList.swift
│   │       ├── PromotionManifest*.swift
│   │       ├── PromotionEligibility.swift
│   │       ├── PromotionSelection.swift
│   │       ├── PromotionStateStore.swift
│   │       ├── PromotionUsedCampaignOptions.swift
│   │       └── Resources/campaigns.json
│   ├── KeyVoxVoiceActivity/
│   │   └── Sources/
│   │       ├── KeyVoxVoiceActivity/
│   │       │   ├── LiveVoiceActivityDetector.swift
│   │       │   ├── VoiceActivityAnalyzing.swift
│   │       │   ├── VoiceActivityConfiguration.swift
│   │       │   ├── VoiceActivityDetector.swift
│   │       │   ├── VoiceActivityModelResource.swift
│   │       │   ├── WhisperRuntimeLogFilter.swift
│   │       │   └── Resources/ggml-silero-v5.1.2.bin
│   │       ├── KeyVoxSpeechRuntime/SpeechRuntime.swift
│   │       └── CWhisper/
│   ├── KeyVoxWhisper/
│   │   └── Sources/KeyVoxWhisper/
│   │       ├── Whisper.swift
│   │       ├── WhisperComputePolicy.swift
│   │       ├── WhisperEncoderConfiguration.swift
│   │       ├── WhisperLanguage.swift
│   │       ├── WhisperParams.swift
│   │       ├── WhisperParamsSnapshot.swift
│   │       └── Wordings/
│   ├── KeyVoxParakeet/
│   ├── KeyVoxLocalInference/
│   │   ├── Artifacts/
│   │   └── Sources/KeyVoxLocalInference/
│   │       ├── DraftedReplyRuntime.swift
│   │       ├── DraftedReplyWriter.swift
│   │       ├── DraftingCheck.swift
│   │       ├── LocalLanguageModel.swift
│   │       ├── LocalLanguageModelGPUOffloadMode+Logging.swift
│   │       ├── ProcessInfo+XCTest.swift
│   │       ├── LlamaContextFactory.swift
│   │       ├── LlamaContextSize.swift
│   │       ├── LlamaLocalLanguageModel*.swift
│   │       ├── GuessedReplyWriter.swift
│   │       ├── LlamaBackendFunction.swift
│   │       ├── LlamaLoadedModel.swift
│   │       ├── SingleTokenKernels.swift
│   │       ├── SourceTextDraft.swift
│   │       └── LocalInferenceCancellationToken.swift
│   ├── KeyVoxStyleRewrite/
│   │   └── Sources/KeyVoxStyleRewrite/
│   │       ├── FirstLetterCase.swift
│   │       ├── HalfFinishedCorrectionFinisher.swift
│   │       ├── OutputRepair/
│   │       │   ├── OutputRepair.swift
│   │       │   ├── Repairs/
│   │       │   │   ├── APStyleNumberRepair.swift
│   │       │   │   ├── AddressFactRepair.swift
│   │       │   │   ├── DeletedPhraseCommas.swift
│   │       │   │   ├── DictatedCurrencyRepair.swift
│   │       │   │   ├── DictatedNumberAgreement.swift
│   │       │   │   ├── MoneyDriftRepair.swift
│   │       │   │   ├── MoneyFactRepair.swift
│   │       │   │   ├── NumberEvidenceRepair/
│   │       │   │   │   ├── MovedNumber.swift
│   │       │   │   │   ├── NumberEvidenceRepair.swift
│   │       │   │   │   └── UnsupportedCurrencyEvidenceRepair.swift
│   │       │   │   ├── NumberSeparatorEvidenceRepair.swift
│   │       │   │   ├── PunctuationRepair.swift
│   │       │   │   ├── SplitPriceRepair.swift
│   │       │   │   ├── SpokenCentsAgreement.swift
│   │       │   │   └── TerminalPunctuationBoundaryRepair.swift
│   │       │   └── Support/
│   │       │       ├── CalendarNames.swift
│   │       │       ├── CurrencyUnits.swift
│   │       │       ├── DictatedAmountPhrase.swift
│   │       │       ├── DictatedCurrency.swift
│   │       │       ├── DictatedLowNumbers.swift
│   │       │       ├── DictatedMoney.swift
│   │       │       ├── DictatedNumber.swift
│   │       │       ├── MeasureUnits.swift
│   │       │       ├── MoneyFormatting.swift
│   │       │       ├── MoneyWords.swift
│   │       │       ├── NumberAlignment.swift
│   │       │       ├── NumberEvidence.swift
│   │       │       ├── NumeralContext.swift
│   │       │       ├── OrdinalValueCache.swift
│   │       │       ├── RepairAnalysisCache.swift
│   │       │       ├── RepairMatching.swift
│   │       │       ├── RepairNumberParsing.swift
│   │       │       ├── RepairTokenization.swift
│   │       │       ├── SpelledNumberGrammar.swift
│   │       │       ├── SpokenCardinal.swift
│   │       │       ├── SpokenCents.swift
│   │       │       ├── SpokenClockTime.swift
│   │       │       ├── SpokenCorrections.swift
│   │       │       ├── SpokenDecimal.swift
│   │       │       ├── SpokenFraction.swift
│   │       │       ├── SpokenMagnitude.swift
│   │       │       ├── SpokenNumber.swift
│   │       │       ├── SpokenNumberValue.swift
│   │       │       ├── SpokenUnit.swift
│   │       │       ├── SpokenWholeNumber.swift
│   │       │       ├── WrittenNumberForm.swift
│   │       │       └── WrittenPrice.swift
│   │       ├── PassageRewriter.swift
│   │       ├── Resources/
│   │       │   ├── Localizable.xcstrings
│   │       │   └── money_words.txt
│   │       ├── SkippedPassages/
│   │       │   ├── DictatedPassageBoundaries.swift
│   │       │   ├── RewrittenListItems.swift
│   │       │   ├── SentencePunctuation.swift
│   │       │   ├── SkippedPassageComparison.swift
│   │       │   ├── SkippedPassageJoiner.swift
│   │       │   ├── SkippedPassageRestorer.swift
│   │       │   └── WordRunAlignment.swift
│   │       ├── StyleRewriteDictationConfiguration.swift
│   │       ├── StyleRewritePromptLeakGuard.swift
│   │       ├── StyleRewriteTextTransformer.swift
│   │       └── WholeHourTimes.swift
│   └── KeyVoxVibesAdapters/
├── Tools/
├── build/
└── README.md
```


## Core Runtime Flow

1. `Core/KeyboardMonitor.swift` publishes trigger/shift/escape/caps-lock state.
2. `Core/Transcription/TranscriptionManager*.swift` drives app state: `idle -> recording -> transcribing -> idle`.
3. `Core/Audio/AudioEngineInputCapture.swift` binds the selected macOS input device to `AVAudioEngine`, exposes its complete hardware input stream, and hands every channel to `AudioRecorder`; `AudioRecorder+Streaming.swift` deterministically sums all exposed channels before converting the result to mono Float32 frames at 16kHz.
4. `App/AppServiceRegistry.swift` routes dictation through `SwitchableDictationProvider`, normalizes active-provider selection, synchronizes the device-local Whisper language, composes one health-routed linguistic analyzer, and binds install-time Whisper and Parakeet preloading to the downloader.
5. Both providers use the shared detector from `KeyVoxVoiceActivity` as a no-speech gate. Whisper additionally maps its speech segments through `WhisperSpeechRangePlanner` to skip chunks with no overlap and compact selected speech ranges before decoding; Parakeet uses VAD only to reject a whole capture and otherwise keeps its original chunk audio.
6. `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/AudioParagraphChunker.swift` detects long internal silence and computes conservative chunk boundaries shared by both providers, placing forced long-chunk boundaries outside the VAD speech segments each provider supplies.
7. `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperService.swift` or `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/ParakeetService.swift` transcribes the chunk stream through the active provider and stitches chunk text with paragraph or space separators.
8. `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/TranscriptionPostProcessor.swift` uses the shared linguistic analyzer while orchestrating email pre-normalization, dictionary correction, spoken colon/quantity/math normalization, list formatting, late cleanup, date/time/email/website repair, numeric grouping, whitespace/capitalization, terminal punctuation, and all-caps finishing through focused helpers under `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/`.
9. `Core/Vibes/MacVibesCoordinator.swift` optionally runs local KeyVox Vibes rewrites through `MacLocalStyleRewriteTextTransformer`, `MacLocalRewriteInferenceService`, `Packages/KeyVoxLocalInference`, and bundled LoRA adapters from `Packages/KeyVoxVibesAdapters` when Vibes AI is installed, carrying the provider-reported language into shared output repair.
10. `Core/Services/Paste/PasteService.swift` resolves macOS editor context through its composition coordinators, delegates leading capitalization, leading spacing, adjacent terminal-punctuation, and trailing-separator policy to `Packages/KeyVoxTextComposition`, then inserts text via Accessibility first and menu-bar Paste fallback second.
11. `Core/Overlay/OverlayManager.swift` owns overlay lifecycle orchestration and delegates motion/persistence helpers.
12. `Core/Overlay/AudioIndicatorDriver.swift` owns generic indicator timing, smoothing, stale-sample handling, and the current timeline state.
13. `Views/RecordingOverlay.swift` hosts overlay visibility behavior and hands the indicator driver to the branded renderer, which reads its state on each display frame.
14. `Views/Components/LogoBarView.swift` renders standalone and recording-reactive KeyVox logo presentations; reusable temporary pill rendering lives in the dedicated overlay pill components.

## Key Components

### Shared Linguistic Analysis

- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/LinguisticAnalyzing.swift`
  - Defines the text, optional UTF-16 range, optional language, requested features, grouping, and result boundary used by linguistic consumers.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/LinguisticAnalysisHealth.swift`
  - Validates returned tokens and requested evidence against the effective caller range while preserving punctuation-only subranges as valid inconclusive analysis.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/HealthRoutingLinguisticAnalyzer.swift`
  - Keeps healthy native analysis primary, resolves the portable analyzer lazily after an unhealthy result, latches that route by normalized language, and reports the selected provider and reason.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/LinguisticAnalyzerFactory.swift`
  - Composes the analyzer and loads the perceptron and WordNet resources only for a request whose normalized language matches the configured portable language.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/PerceptronLinguisticAnalyzer.swift`
  - Supplies portable token boundaries and grammatical roles with WordNet-backed lexical resolution where requested.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxLinguistics/NumberMeaning.swift`
  - Reads from the roles and lemmas around a number whether it is the value of something, for time cleanup and Vibes repair.
- `macOS/KeyVox.xcodeproj/project.pbxproj`
  - Copies `averaged-perceptron-tagger-eng` and `wordnet-3.0` into the application bundle for lazy fallback resolution.

### Shared Style Rewrite Analysis

- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/DictationTextTransforming.swift`
  - Owns language-aware transform requests and language-preserving latest-utterance artifacts.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/SkippedPassages/SkippedPassageRestorer.swift`
  - Puts back stretches of dictation the model skipped, before output repair runs.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/OutputRepair/OutputRepair.swift`
  - Runs deterministic repair with the injected linguistic analyzer and explicit request language.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/OutputRepair/Support/RepairTokenization.swift`
  - Maps word tokens to shared lexical roles and lemmas without constructing a second system tagger.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/OutputRepair/Support/SpelledNumberGrammar.swift`
  - Limits how far one spelled-out number can run, so `RepairNumberParsing` only asks the number formatter about phrases it may accept.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/OutputRepair/Repairs/NumberSeparatorEvidenceRepair.swift`
  - Preserves decimal-versus-time separator facts and keeps the separator the model chose when the dictation does not show which one it is.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/OutputRepair/Repairs/TerminalPunctuationBoundaryRepair.swift`
  - Restores source-backed punctuation clusters containing `!` or an ellipsis between matched words and at the end of rewritten text.
- `Packages/KeyVoxStyleRewrite/Sources/KeyVoxStyleRewrite/OutputRepair/Repairs/MoneyFactRepair.swift`
  - Resolves currency units from available lemma evidence or the token surface while preserving shared number facts.

### Shared Runtime Infrastructure

- `Packages/KeyVoxModels/Sources/KeyVoxModels/WhisperBaseModelArtifact.swift`
  - Owns the shared Whisper Base revision, filename, download URL, and checksum. The Mac catalog adds its host-owned install layout and Core ML acceleration artifact.
- `Packages/KeyVoxModels/Sources/KeyVoxModels/ModelFileIntegrity.swift`
  - Streams installed model files through SHA-256 and reports byte progress without owning download or install state.
- `Packages/KeyVoxState/Sources/KeyVoxState/StateValue.swift`
  - Keeps shared service state portable while mapping directly to `Published` and `ObservableObject` on Apple platforms; `WhisperService`, `ParakeetService`, `DictionaryStore`, and `PromotionCenter` use this boundary.
- `Packages/KeyVoxPromotions/Sources/KeyVoxPromotions/`
  - Owns campaign manifest decoding and retrieval, cached/bundled fallback, version and date eligibility, choosing the leading campaign and passing lasting campaigns' turns on each cold launch, persisted state, repository-cache refresh, and the published `PromotionCenter.currentCampaign` and `PromotionCenter.campaigns` values.
  - Reads the manifest leniently, so a campaign it cannot read drops alone and unreadable optional parts fall back; a campaign's button opens a web page or a named app screen, and it shows only while its `showWhile` facts hold for the host's `PromotionAudience`.
- `Packages/KeyVoxVoiceActivity/Sources/KeyVoxVoiceActivity/`
  - Owns the shared VAD protocol, standard configuration, Silero resource, actor-isolated detector, and speech-segment results used by Whisper and Parakeet, plus the live detector that follows speech probability window by window, and the whisper.cpp console filter it installs, for the live meter.
- `Packages/KeyVoxVoiceActivity/Sources/KeyVoxSpeechRuntime/SpeechRuntime.swift`
  - Exposes the shared `whisper.cpp` runtime bridge consumed by both the VAD detector and `KeyVoxWhisper`.
- `Packages/KeyVoxVoiceActivity/Package.swift`
  - Owns the single `whisper.cpp` XCFramework binary target, vendored under `Artifacts/`; `KeyVoxWhisper` consumes it only through the `KeyVoxSpeechRuntime` product.
- `Packages/KeyVoxVoiceActivity/Artifacts/`
  - Holds the vendored `whisper.xcframework`, built from release source with prebuilt Metal kernels and the Apple whisper.cpp patches in `Tools/Patches/` by `build-whisper-xcframework.sh`, and its provenance README.
- `Packages/KeyVoxLocalInference/Artifacts/`
  - Holds the vendored `llama.xcframework`, whose iPhone and iPad binary `build-llama-ios.sh` rebuilds with the patch in `llama-patches` and whose Apple silicon Mac code `build-llama-mac.sh` rebuilds with the patch in `llama-patches/mac`, and its provenance README.

### App Layer

- `App/KeyVoxApp.swift`
  - App entry point and menu bar scene.
  - Owns onboarding/settings windows via `WindowManager`.
  - Reopen behavior prefers visible non-settings windows (updater, post-update notice, onboarding) before falling back to Settings.
  - Cancels app termination once to close Settings first when the Settings window is visible.
- `App/DockIconVisibilityController.swift`
  - Owns runtime Dock icon visibility by switching between regular and accessory activation policy.
  - Keeps legacy accessory-only macOS builds (`< 15.6`) on accessory policy and only honors the user hide-Dock preference when no managed KeyVox windows are visible.
- `App/WindowManager+Updates.swift`
  - Dedicated updater and post-update notice window lifecycle.
  - Applies updater-specific floating-window centering and stoplight hiding.
  - Keeps update-related window policy out of the primary settings/onboarding window code.
- `App/WindowManager+VibesIntro.swift`
  - Dedicated Vibes intro/help window lifecycle.
  - Hosts the shared Vibes intro window, resolves the SwiftUI fitting size before presentation, and keeps scene-size changes routed through one AppKit resize path.
  - Opens Settings directly to the Style tab when the intro `Try it` action completes.
- `App/WindowManager+FirstDictationOnboarding.swift`
  - Dedicated post-setup first-dictation window lifecycle.
  - Hosts the separate first-dictation flow after setup onboarding completes, animates intro-to-practice resizing from a centered frame, and opens Settings when the user completes or skips the flow.
- `App/WindowManager+AccessibilityGuide.swift`
  - Single entry point for asking for Accessibility access and opening its System Settings page, used by onboarding, the menu bar warning row, and the Accessibility warning panel.
- `App/AccessibilityGuide/*`
  - `AccessibilityGuidePanelController` owns the guide panel's lifetime, position, and layering beside System Settings, `SystemSettingsWindowLocator` finds the area System Settings covers, `AccessibilityGuidePlacement` picks the side with room, and `AccessibilityGuideModel` holds which steps apply.
- `App/MacRuntimeFlags.swift`
  - Centralized macOS environment flag parser for forcing setup onboarding, first-dictation onboarding, the debug microphone picker, debug model-download preview errors, raw-text debug logs, and the KeyVox Vibes intro without clearing persisted defaults.
  - Also parses the debug-only bundled promotion manifest, promotion preview campaign, used-promotion show and reset, and forced fresh-dictionary-install flags.
- `App/AppSettingsStore.swift`
  - Centralized persisted user-preference owner (`triggerBinding`, `autoParagraphsEnabled`, `listFormattingEnabled`, sound settings, onboarding, first-dictation outcome flags, selected microphone, selected Vibe, Vibes trigger-key interactions, hide Dock icon preference, update prompt timestamps, active dictation provider, Whisper dictation language).
  - Single in-memory observable source consumed by settings UI and runtime managers.
  - Validates restored Whisper language identifiers against the shared catalog and defaults missing or unsupported values to Auto Detect.
- `App/AppServiceRegistry.swift`
  - Retains shared runtime services and app-owned sync helpers.
  - Instantiates `WhisperService`, `ParakeetService`, and `SwitchableDictationProvider`.
  - Creates one health-routed linguistic analyzer from app-bundle resources and shares it across Whisper continuation analysis, transcription post-processing, and Mac Vibes output repair.
  - Normalizes active-provider selection changes back into the runtime only when transcription is idle.
  - Applies the persisted Whisper language during composition and keeps later local selection changes synchronized with `WhisperService`.
  - Hooks downloader post-install preparation so Whisper preloads after a Whisper Base install and Parakeet preloads after a Parakeet install, instead of on the first trigger path; a model whose provider is not active unloads again afterwards.
  - Creates the Mac `PromotionCenter` with the current app version, Mac audience, shared defaults, and runtime-selected bundled or remote manifest source.
  - Owns the Mac Vibes local rewrite model manager, inference service, and coordinator without startup Vibes model prewarming.
  - Owns the dedicated weekly stats store/sync subsystem separately from the general iCloud settings coordinator.
- `App/WeeklyWordStatsStore.swift`
  - Dedicated local weekly-usage store for combined weekly word count plus hidden per-installation contribution totals.
  - Persists a stable installation identifier, current-week snapshot, and rollover behavior outside `AppSettingsStore`.
- `App/iCloud/WeeklyWordStatsCloudSync.swift`
  - Dedicated iCloud KVS sync helper for weekly word stats only.
  - Merges same-week per-device totals deterministically and keeps `KeyVoxiCloudSyncCoordinator` focused on dictionary/settings sync.
- `App/iCloud/KeyVoxiCloudSyncCoordinator.swift`
  - Owns macOS iCloud KVS convergence for dictionary entries plus `triggerBinding`, `autoParagraphsEnabled`, and `listFormattingEnabled`.
  - Seeds the ordinary `KeyVox` dictionary entry only when local onboarding, local dictionary state, synchronized dictionary state, and shared installation history all identify a genuine first installation.
  - Records shared installation history without mutating an existing user's dictionary and preserves deletion of the initial entry on later launches.
  - Uses per-setting modified-at timestamps so newer local/remote values win deterministically during bootstrap and live sync.
  - Treats the local dictionary as timestamped local data only when `DictionaryStore.persistedSnapshotModifiedAt` shows a dictionary file was loaded, so a restored timestamp without a local dictionary file cannot overwrite the cloud snapshot; in that state incoming cloud dictionaries apply without timestamp comparison and are written to local storage.
- `App/iCloud/KeyVoxiCloudKeys.swift`
  - Single source of truth for macOS iCloud KVS value keys, the shared installation marker, and per-setting modified-at keys.
- `App/iCloud/KeyVoxiCloudPayloads.swift`
  - Codable payload ownership for dictionary snapshots and per-device weekly word totals exchanged through iCloud KVS.
- `App/UserDefaultsKeys.swift`
  - Single source of truth for app preference keys.
- `Views/Onboarding/OnboardingView.swift`
  - Owns the first-run route from the animated welcome screen through language selection and setup.
  - Persists the selected Whisper language before presenting model and permission setup.
- `Views/Onboarding/OnboardingWelcomeScreen.swift`
  - Owns the staged logo, title, subtitle, and primary-action reveal animation.
- `Views/Onboarding/OnboardingLanguageScreen.swift`
  - Presents searchable Whisper languages plus Auto Detect and returns the selected language to the flow owner.
- `Views/Onboarding/OnboardingSetupScreen.swift`
  - Owns model download, microphone, and Accessibility setup while preserving the route back to language selection.
  - Delegates microphone authorization and selection state to `OnboardingMicrophoneStepController`.
- `Views/FirstDictation/*`
  - Separate optional first-dictation flow shown after setup onboarding, not inside `OnboardingView`.
  - `FirstDictationIntroView` owns the try/skip choice, `FirstDictationPracticeView` owns the focused practice field and instruction copy, `FirstDictationOptionKeyPromptView` renders the configured trigger key, and `FirstDictationSuccessCelebrationView` owns the success animation.
  - `FirstDictationOnboardingFlowView` keys completion off successful dictation revisions and verifies the focused field contains the latest dictated text.
- `Views/Onboarding/OnboardingMicrophoneStepController.swift`
  - Owns onboarding microphone authorization and no-built-in gating behavior.
  - Drives microphone-step completion state and prompt visibility.
- `Views/Onboarding/OnboardingMicrophonePickerView.swift`
  - Presentation-only onboarding modal for required microphone selection confirmation.
  - Uses the shared app action button treatment for the microphone confirmation action.
- `Views/Components/MacAppTheme.swift`
  - Shared macOS app-window theme tokens for settings, onboarding, updater, and related modal surfaces.
  - Owns the standard main-window background color (`#1A1740` equivalent) plus reusable card/icon/sidebar/stroke accents.
  - Explicitly excludes `StatusMenuView` and warning overlays from the shared theme boundary.
- `Views/Components/WindowDragGestureModifier.swift`
  - Shared window-dragging surface used by movable macOS windows and overlays.
  - Uses `WindowDragGesture` on supported systems and falls back to AppKit `performDrag(with:)` on earlier supported macOS versions.
  - Lets each caller choose whether dragging can activate a nonactive window.
- `Views/Components/WindowVisibilityReader.swift`
  - Reports whether the hosting window is on screen, following it as it is ordered out, minimized, and shown again while keeping its content.
- `Views/Components/DictionaryFloatingAddButton.swift`
  - Shared floating circular add action used by the dictionary settings surface.
- `Views/Components/LogoBarView.swift`
  - Single branded Mac logo file.
  - Provides standalone logo presentation (`LogoBarView(size:)`) and recording-indicator presentation (`LogoBarView(phase:driver:ringColor:)`).
  - Contains the proprietary ring/glow/bar/ripple visual language and visual tuning.
  - Gives the standalone logo's bar shape, colors, and ripple values to `WaveBarsView`, and moves its bars only while `WindowVisibilityReader` reports its window on screen.
- `Views/Components/WaveBarsView.swift`
  - Neutral row of glowing bars whose heights follow a moving wave, stepped by its own timer while it is in a window and allowed to move.
  - Moves existing layers on each step instead of updating SwiftUI views, and rounds bar edges to window pixels like SwiftUI, including while an animation carries the view.
- `Views/Components/OverlayPillView.swift`
  - Neutral shared temporary-pill renderer for normal, processing, and completed presentation with injected icon content.
  - Owns the capsule, title, completion stroke, common sizing, and shared animation surface without owning Vibe or formatting copy.
- `Views/Components/OverlayPillProcessingIcon.swift`
  - Shared two-layer processing pulse used by both the Vibes logo and formatting SF Symbols.
  - Keeps the decorative glow layer hidden from accessibility while leaving the foreground icon's semantics to its owning presentation.
- `Views/Components/VibePillView.swift`
  - Vibe-specific pill content layered onto `OverlayPillView` and the shared processing-icon renderer.
- `Views/Components/MacFormattingPillView.swift`
  - Formatting-specific List/Paragraph titles, SF Symbols, enabled-state color, and the Paragraph-specific content spacing used by the shared pill renderer.
- `Views/Components/SelectedVibeLabel.swift`
  - Small recording-time Vibe label shown below the floating logo when a non-None Vibe is selected.
  - Lives outside `RecordingOverlay` layout so it does not affect the logo panel's position or animation.
- `Views/RecordingOverlay.swift`
  - Thin overlay shell for visibility animation, panel sizing, and ring-color selection.
  - Feeds recorder-derived indicator samples into `AudioIndicatorDriver` and renders `LogoBarView`.
- `Views/VibePillOverlay.swift`
  - Owns the cycle-pill presentation controller and forward flip animation used for double-tap Vibe cycling.
- `Views/Components/OverlayPillOverlay.swift`
  - Generic standalone-pill visibility shell shared by Vibe and formatting feedback.
- `Views/Settings/SettingsView+DictationModels.swift`
  - User-facing `Active Model` settings card for provider selection plus install/remove/progress/error state per model.
  - Attaches the language row beneath the model controls and delegates its presentation to `DictationLanguageSection`.
  - Falls back to the first ready provider when the persisted active selection is no longer installable/selectable.
  - Only surfaces Parakeet on supported systems; unsupported selections normalize back to Whisper in `AppSettingsStore`.
- `Views/Settings/DictationLanguageSection.swift`
  - Uses the standard Mac `SettingsRow` and menu-picker pattern to display and select the current Whisper language from `WhisperBaseLanguageCatalog`.
  - Keeps the dropdown visible but disabled on Auto Detect for Parakeet and owns the nearby FAQ guidance copy.
- `Views/Settings/SettingsView+Legal.swift`
  - Bundled project/license/OFL/pronunciation/third-party notices viewer presented from Settings.
- `Views/Components/ApproximateDownloadSize.swift`
  - Holds the approximate Whisper, Parakeet, and Vibes AI download sizes and writes them with the user's language's byte units; `DictationModelID+ApproximateSize.swift` reads it.
- `Views/Components/MenuPickerWidth.swift`
  - Keeps a menu picker at its usual width and widens it only when the selected title needs more room; the Trigger Key and dictation Language pickers in Settings use it.
- `Views/Components/ConfirmDeletePromptView.swift`
  - Reusable destructive confirmation sheet used for dictionary-entry deletion and Vibes AI model deletion.
- `Views/VibesIntro/MacVibesIntroWindowView.swift`
  - Shared Mac Vibes intro window shell.
  - Owns the top-right close control, centered footer action, dynamic content-size measurement, Scene B standalone help behavior, and the `Try it` readiness gate.
- `Views/VibesIntro/MacVibesIntroSceneAView.swift`
  - Scene A presentation for introducing KeyVox Vibes and style examples.
- `Views/VibesIntro/MacVibesIntroSceneBView.swift`
  - Scene B presentation for trigger-key Vibes behavior, tap-to-Vibe, undo, and local-first messaging.
- `Views/VibesIntro/MacVibesIntroSceneCView.swift`
  - Scene C presentation for Vibes AI readiness.
  - Owns the intro install/download card, ready-row copy/icon swap, and shared progress presentation.

### Core Managers

- `Core/Transcription/TranscriptionManager.swift`
  - Owns runtime state, dependencies, active-provider pipeline composition, initialization, and teardown for the macOS dictation manager.
  - Publishes `successfulDictationRevision` as a monotonic in-memory signal for UI that needs to react to every successful dictation, including repeated identical text.
  - Hides the recording overlay from the paste-completion callback while still transcribing and supplies `DictationPipeline` with the Vibes coordinator's deterministic-variant requirement.
- `Core/Transcription/TranscriptionManager+Bindings.swift`
  - Binds keyboard/caps-lock/model readiness publishers into runtime availability, trigger orchestration, formatting-shortcut monitor eligibility, overlay hands-free state, and the end of each dictation's Vibes model use.
- `Core/Transcription/SpeechModelReadinessBinding.swift`
  - Loads the active provider's model when installed model files become ready and unloads a provider whose files are gone.
- `Core/Transcription/TranscriptionManager+RecordingSession.swift`
  - Starts/stops recordings, routes transcribe -> post-process -> paste through internal `DictationPipeline`, and records spoken-word totals through `WeeklyWordStatsStore`.
  - Chooses list render mode (`multiline` vs `singleLineInline`) from focused target context before post-processing.
  - Persists the most recent successful final transcription for the Settings Home tab card.
  - Marks `hasCompletedFirstDictation` on successful normal dictation and triggers popup eligibility when the first successful dictation happens outside the first-dictation window.
  - Stops and discards an in-progress ordinary recording when a consumed formatting chord takes ownership, then runs the latest-insertion change after recorder shutdown.
- `Core/Transcription/TranscriptionManager+OverlayAndDebug.swift`
  - Keeps overlay hands-free visual updates, playback sound effects, and debug-only transformation-speed logging out of recording-session flow.
- `Core/Transcription/DictationDeliveryGate.swift`
  - Decides which dictation may still insert its text, so one cancelled with Esc is dropped even when its rewrite finishes later.
- `Core/Transcription/SpeechModelIdleRelease.swift`
  - Unloads the Whisper model once dictation has been idle for its delay, and waits another delay while the app is busy. `TranscriptionManager` supplies the busy check and the activity that restarts the delay.
- `Core/DictationTriggerController.swift`
  - Owns trigger press/release orchestration, pending-stop handling, deferred recording start, hands-free lock mode, and escape cancellation.
  - Delegates recording/transcription actions back to `TranscriptionManager` through a narrow runtime protocol and delegates Vibes quick-tap apply/undo/cycling behavior to `MacVibesTriggerActionController`.
  - Hands consumed trigger+L/P interactions to `MacFormattingTriggerActionController`, cancels the current Vibe interaction, and prevents trigger release from becoming a recording or Vibe action.
- `Core/Vibes/MacVibesCoordinator.swift`
  - Mac-owned local style rewrite coordinator for KeyVox Vibes.
  - Resolves the selected Vibe through local model readiness, prewarms requested styles, transforms pipeline output with its explicit language code, and releases the local rewrite runtime once no dictation or transform needs it.
  - Reports `requiresDeterministicVariantsForOutputProcessing` only while the resolved Vibe uses a model rewrite, so ordinary dictation delivers text before deterministic variants are built.
- `Core/Vibes/MacVibesReadinessPrewarmer.swift`
  - Defines the old install-readiness prewarm helper, but the app runtime does not retain it because Vibes AI should not load at app launch or immediately after reinstall.
- `Core/Vibes/MacVibesIntroController.swift`
  - Owns one-time cold-launch Vibes intro eligibility after main onboarding and a completed-or-skipped first-dictation outcome.
  - Persists the seen flag and supports the local force-show environment flag used by the Mac debug scheme.
- `Core/Vibes/MacLocalRewriteModelCatalog.swift`
  - Mac-local source of truth for the Vibes GGUF model descriptor, artifact metadata, install manifest filename, and LoRA adapter filenames.
- `Core/Vibes/MacLocalRewriteModelManager.swift`
  - Checks free space, then downloads, stages, validates, promotes, deletes, and publishes install state for the Mac Vibes AI model under Application Support.
  - Continues an interrupted download through `ResumableFileDownload` and clears leftover staging at launch.
  - Resolves bundled LoRA adapters through `KeyVoxVibesAdapters` before falling back to installed adapter paths.
- `Core/Vibes/MacLocalRewriteInferenceService.swift`
  - Caches the loaded local rewrite model per model URL and adapter URL.
  - Starts the llama.cpp runtime in the background, without a model, when a Vibes AI download begins.
  - Unloads the cached model when the installed model is invalidated or the Mac Vibes coordinator releases the transform lifecycle.
  - Requests automatic GPU offload from `KeyVoxLocalInference`; the package runtime gates that to macOS Sequoia (15) and newer, with macOS Ventura/Sonoma (13.5-14.x) remaining CPU-only.
- `Core/Vibes/MacLocalStyleRewriteTextTransformer.swift`
  - Bridges shared style rewrite requests into Mac local inference and supplies the app's shared linguistic analyzer for output repair.
  - Maps `polished` to the polished LoRA and `casual`/`chill` to the casual LoRA.
  - Cancels pending prewarm work and unloads the local rewrite inference cache when resources are released.
  - Logs prewarm, LoRA-missing, metrics, and failure diagnostics in debug builds.
- `Core/Vibes/MacVibesAccessMatrix.swift`
  - Pure settings-state resolver for Mac Vibes install/download/repair/ready UI.
  - Emits structural state only; user-facing copy stays in the owning settings views.
  - Mac Vibes have no trial, unlock, purchase, restore, or paywall branches.
- `Core/Vibes/MacDictationChangeController.swift`
  - Captures the latest inserted dictation session and safely applies Vibe or deterministic paragraph/list changes only when the focused field still contains the untouched insertion before the caret.
  - Preserves the provider-reported language, all four deterministic variants, all-caps presentation, active/previous Vibe state, and rendered results cached by deterministic state plus Vibe.
- `Core/Vibes/MacFormattingShortcutMonitor.swift`
  - Accessibility-gated `CGEventTap` monitor that tracks the configured left/right trigger binding, consumes physical L/P key-down and matching key-up events, suppresses repeats, and restores a disabled tap.
  - Starts only after Accessibility is already trusted; app launch must not request or move the existing permission prompt.
- `Core/Vibes/MacFormattingShortcutStateMachine.swift`
  - Pure modifier/chord decision state for trigger binding specificity, L/P mapping, repeat suppression, key-up consumption, onboarding, and runtime eligibility.
- `Core/Vibes/MacFormattingTriggerActionController.swift`
  - Owns formatting-pill feedback and delegates latest-insertion changes to `MacDictationChangeController` without changing saved paragraph/list preferences.
- `Core/Vibes/MacTriggerTapClassifier.swift`
  - Small deterministic helper for single-tap vs double-tap classification.
  - Ignores negative tap intervals so out-of-order timestamps cannot become a double tap.
- `Core/Vibes/MacVibesTriggerActionController.swift`
  - Owns quick-tap press timing, pending single-tap work, Vibe apply/undo dispatch, and double-tap Vibe cycling outside `TranscriptionManager`.
  - Treats a release as a quick tap only for a non-negative press duration within the quick-tap limit.
  - Respects `AppSettingsStore.vibesTriggerKeyInteractionsEnabled`; when disabled, trigger-key taps fall through to normal dictation behavior without Vibes single-tap, double-tap, or pill-handoff behavior.
- `Core/Services/Paste/PasteService.swift`
  - Owns paste insertion plus latest untouched insertion verification/replacement used by Mac Vibes apply/undo.
  - Requires the exact original process, AX element, target range, and selection snapshot before replacement and falls back conservatively when Accessibility cannot prove the insertion is still safe to mutate.
- `Core/Services/Paste/Accessibility/PasteUntouchedInsertionAuthorizer.swift`
  - State owner for latest-insertion token capture, validation, invalidation, and successful-replacement advancement.
  - Resolves current AX context through the existing replacer and rejects process, element, target-range, or selection mismatches before PasteService mutates text.
- `Core/Services/Paste/Accessibility/PasteUntouchedInsertionReplacer.swift`
  - Resolves the exact current Accessibility target for an authorized latest insertion and performs replacement through confirmed selected-text or whole-value writes, with menu fallback only when direct mutation cannot be proven safe.
  - Owns newline-normalized target recovery, post-write verification, tracked value-target continuity, and final caret placement; it does not authorize whether an insertion may be changed.
  - Newline-normalized recovery also ignores invisible Unicode format characters, but only at the expected text's line-break boundaries.
- `Core/Services/Paste/Accessibility/PasteUntouchedInsertionToken.swift`
  - Immutable authorization record for the latest successful insertion, binding replacement to its original PID and AX target context.
  - Allows a successful replacement to advance only within the same process, AX element, and target start location.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationPipeline.swift`
  - Boundary helper for transcribe -> post-process -> paste orchestration with injected dependencies for smoke/integration tests.
  - Carries the provider-reported language into text-processing context and the final result so downstream consumers do not infer language from text.
  - Treats the host-provided dictionary-hint flag as an audio/silence eligibility signal and enables prompting only when the supplied user dictionary is nonempty.
  - Builds the four deterministic paragraph/list variants before output processing only when the host's variant-requirement provider says so; otherwise it delivers the selected text first and builds the variants afterward. The variant matching the active settings reuses the already processed text, the others share one `TranscriptionCleanupContext` with it, and all variants are in the result before completion.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationPromptEchoGuard.swift`
  - Post-transcription guard that suppresses likely dictionary-prompt echo output by treating repetitive prompt-like text as no-speech.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/TranscriptionPostProcessor.swift`
  - Post-transcription orchestration using the injected shared linguistic analyzer (email pre-normalization, dictionary correction, idiom/colon/spoken-quantity/math/list passes, laughter/spam/model-artifact/time/date/email/website/numeric grouping cleanup, then whitespace, spoken terminal punctuation, sentence capitalization, ellipsis continuation casing, terminal-time and terminal-period completion, model ellipsis artifact removal, and all-caps finishing).
  - Rebuilds and applies matching from the supplied persisted dictionary entries without adding hidden app or product entries.
  - Runs its stages in four groups (before lists, lists, after lists, finishing) that runs of the same dictation can share.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/TranscriptionCleanupContext.swift`
  - Holds one dictation's dictionary, language, and stage outputs. A stage group's output is reused only for exactly the same input, and the context is dropped with the dictation.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/AudioParagraphChunker.swift`
  - Shared conservative silence/fallback chunking used by both Whisper and Parakeet services.
  - Accepts VAD speech segments and places forced fallback boundaries outside them when the allowed window has a gap, falling back to the RMS-based search otherwise.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationDeterministicState.swift`
  - Shared paragraph/list state value used by both iOS and macOS latest-insertion changes.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationDeterministicVariantResolver.swift`
  - Selects the target state and saved or rendered source variant for paragraph/list changes.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationDeterministicTextFormatter.swift`
  - Owns paragraph collapse, ordered-list line preservation, and post-rewrite layout adjustment.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/SwitchableDictationProvider.swift`
  - Small provider router that swaps the active dictation backend without changing host-side transcription call sites.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictionaryCheckingProvider.swift`
  - Internal contract of the providers that can check dictionary entries against the recording.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/TimeExpressionNormalizer.swift`
  - Isolated time-shape and meridiem normalization helper used by post-processing.
  - Rejects meridiem matches that continue an already colon-separated number so compact times such as `810 PM` normalize exactly once to `8:10 PM`.
  - Leaves a value before a part of the day as the number it is.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/Math/MathExpressionNormalizer.swift`
  - Deterministic math phrase/operator normalization (`plus/minus/times/divided by`, exponents, percent, chained expressions) with protected URL/email/code/time/date/version spans.
  - Strips terminal punctuation only for standalone math utterances while preserving sentence punctuation.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/LaughterNormalizer.swift`
  - Dedicated laughter normalization pass (`ha-ha` and `ha ha` -> `haha`) separated from time normalization.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/CharacterSpamNormalizer.swift`
  - Collapses model character-spam runs (same non-whitespace character repeated 16+ times) to a single character.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/AsteriskCensorshipArtifactNormalizer.swift`
  - Repairs narrow provider asterisk-censorship artifacts before downstream time/email/website/capitalization finishers.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/WhitespaceNormalizer.swift`
  - Render-mode-aware whitespace normalization (`.multiline` paragraph preservation vs `.singleLineInline` flattening).
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/SentenceCapitalizationNormalizer.swift`
  - Sentence-start/text-start/line-break capitalization with email/domain safety guards.
  - Does not treat periods inside dotted abbreviations as sentence boundaries.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/ColonNormalizer.swift`
  - Converts spoken forms of `colon`, with lightweight homophone tolerance, into punctuation (`:`) when words come before and after it in the sentence, keeping the word for dictionary entries, `PunctuationNamePhrases` phrases, after a determiner or preposition unless the written word follows an `ExamplePhrases` phrase without running straight into a conjunction or preposition, or before words that need it as a noun.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/TerminalPunctuationNormalizer.swift`
  - Converts eligible spoken punctuation commands into `?`/`!`/`.`/`,` during post-processing (`question mark`, `exclamation point`/`mark`, `period`, `full stop`, `comma`), keeps `period` and `comma` as words after a determiner, at the end of a describing phrase, inside a `PunctuationNamePhrases` phrase, or before words that need them as a noun, collapses repeated or mixed commands into one mark, lowercases a transcriber capital after a spoken comma through `ContinuationCasingPolicy`, and appends terminal periods for sentence-like outputs ending in formatted times when punctuation is absent.
  - Converts three consecutive spoken dot commands into an ellipsis character, rewrites the model's dotted-word ellipsis artifact into a period run for later artifact removal, and repairs a plural-possessive artifact on an ordinary noun after a preposition and determiner before the terminal symbol.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/TerminalPeriodNormalizer.swift`
  - Appends a terminal period to multi-word prose without sentence punctuation, skips lists, list items, and non-prose shapes, and removes a lone terminal period from single-word output; output that ends with a spoken period or comma is left as spoken.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/EllipsisContinuationNormalizer.swift`
  - Lowercases the first letter of a word that continues after an ellipsis unless `ContinuationCasingPolicy` keeps its capital.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/ContinuationCasingPolicy.swift`
  - Decides whether a capital opening a continuation after an ellipsis or spoken comma belongs to the word: first-person pronoun forms, internal-uppercase tokens, capital-only words from `CapitalizedSpellings`, names that still read as content words in lowercase, recognized name phrases, dotted acronyms, and supplied dictionary entries keep it.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/ModelEllipsisArtifactNormalizer.swift`
  - Removes runs of three or more ASCII periods as model artifacts after terminal-period completion, keeping one space only when the removal would join two word characters.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/AllCapsOverrideNormalizer.swift`
  - Final independent override that uppercases post-processed output when Caps Lock mode is enabled.
- `Core/KeyboardMonitor.swift`
  - Global/local key monitors with left/right modifier specificity.
  - Default trigger binding is `rightOption`.
  - Publishes live Caps Lock state used to enable forced all-caps output mode.
  - Mirrors persisted trigger binding from `AppSettingsStore`; owns runtime key state only.
  - After Accessibility is trusted, runs a listen-only session event tap that records physical modifier timestamps and publishes `commandVPressedSignal` for Command-V key-downs.
  - Pairs each modifier `NSEvent` only with a recorded timestamp that matches its own timestamp within a small tolerance, discards older unmatched entries, and clears recorded timestamps when a disabled tap is re-enabled.
- `Core/Overlay/OverlayManager.swift`
  - Floating overlay lifecycle orchestration and visibility.
  - Owns recording overlay windows, generic standalone Vibe/formatting pills, recording-time selected-Vibe labels, and cycle-pill window reuse/handoff.
  - Releases the main panel's SwiftUI content once the hide animation ends, so no indicator or pill animation runs behind a hidden panel; every show installs fresh content.
- `Core/Overlay/AudioIndicatorDriver.swift`
  - Generic audio-indicator driver for overlay/logo timing.
  - Owns smoothing, stale-sample handling, phase progression, and the current timeline state.
  - Does not publish timeline state; the renderer's display-synced timeline is the only thing that redraws the indicator.
  - Keeps reusable indicator types neutral (`AudioIndicatorPhase`, `AudioIndicatorSignalState`, `AudioIndicatorSample`, `AudioIndicatorTimelineState`) and non-branded.
- `Core/Overlay/OverlayMotionController.swift`
  - Fling/reset motion sequencing, timers/work items, and programmatic motion guards.
- `Core/Overlay/OverlayScreenPersistence.swift`
  - Per-display persistence using preferred-display key + origins-by-display map plus legacy migration.
- `Core/Overlay/OverlayPanel.swift`
  - NSPanel event capture for drag velocity sampling and double-click reset trigger.
- `Core/Overlay/OverlayFlingPhysics.swift`
  - Pure fling impact/reflection/duration helpers used by motion control.
- `Core/Overlay/OverlayTypes.swift`
  - Shared neutral fling-impact models used across overlay physics and motion orchestration.
- `Core/AudioDeviceManager.swift`
  - Microphone discovery and selection policy.
  - Uses `AppSettingsStore.selectedMicrophoneUID` for persisted selection.
- `Core/ModelDownloader/ModelDownloader.swift`
  - Model-aware macOS downloader and install-state owner for `Whisper Base` and `Parakeet TDT v3`.
  - Owns one active download at a time, per-model state publication, and post-install preparation hooks.
- `Core/ModelDownloader/DictationModelCatalog.swift`
  - Source of truth for model IDs, install layouts, remote artifact metadata, and progress byte accounting.
- `Core/ModelDownloader/DictationModelInstallManifest.swift`
  - Decodable manifest model used by strict staged-install validation for manifest-backed providers.
- `Core/Downloads/ResumableFileDownload.swift`
  - Downloads one model file into a partial file, continues it on the next attempt, and hands over only a file that matches its checksum.
- `Core/ModelDownloader/ModelDownloadTransport.swift`
  - Small transport/progress abstractions used to keep downloader execution and tests isolated from direct `URLSession` coupling.
  - Runs one `ResumableFileDownload` per model file in a shared session and stops them together.
- `Core/ModelDownloader/ModelDownloader+StagedFiles.swift`
  - Resolves what an interrupted download left in staging, counts it against the free-space requirement, and clears it at launch.
- `Core/ModelDownloader/InstalledDictationModelLocator.swift`
  - Resolves rooted install locations, performs legacy Whisper migration, and separates fast readiness checks from strict manifest-backed validation.
- `Core/ModelDownloader/ModelDownloader+DownloadLifecycle.swift`
  - Owns download completion and failure handling, progress totals, staged promotion, strict post-install validation, and per-download completion sequencing.
- `Core/ModelDownloader/ModelDownloader+Validation.swift`
  - Validates legacy Whisper installs and strict manifest-backed subdirectory installs before marking models available.
- `Core/Audio/AudioRecorder.swift`
  - Audio-recorder state holder and public orchestration entrypoints (`startRecording`, `stopRecording`).
- `Core/Audio/AudioEngineInputCapture.swift`
  - Selected-device `AVAudioEngine` capture boundary for macOS input hardware.
  - Resolves the selected capture UID to its CoreAudio device, binds that device to the engine input unit, and configures the input unit's client stream from the complete hardware input format before installing the tap.
- `Core/Audio/AudioRecorder+Session.swift`
  - Selected-device resolution plus capture-engine lifecycle setup and teardown.
- `Core/Audio/AudioRecorder+Streaming.swift`
  - Deterministic all-channel summing with clipping protection, mono conversion/downsampling, frame buffering, and quiet/dead/active waveform state updates scaled by live speech probability.
- `Core/Audio/AudioRecorder+PostProcessing.swift`
  - Stop-time gap removal, normalization, capture classification, and final output frame selection.
- `Core/Audio/AudioRecorder+Thresholds.swift`
  - Input-volume-based threshold profile calibration and CoreAudio scalar lookup helpers.
- `Core/Audio/MacSoundCuePlayer.swift`
  - Plays named system sound cues through `AVAudioPlayer`, retaining each player only until it finishes or fails to decode.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Audio/AudioCaptureClassification.swift`
  - Centralized per-capture classification (absolute silence, long true silence, likely-silence rejection).
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Audio/AudioSilencePolicy.swift`
  - Shared thresholds/rules for low-confidence capture rejection and long true-silence detection.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Audio/AudioSignalMetrics.swift`
  - Pure signal metrics (RMS, peak, true-silence window ratio) used by capture classification.

### Service Layer (`Core/Services` + `Packages/KeyVoxCore/Sources/KeyVoxCore/Services`)

- `Core/Services/AppUpdateService.swift`
  - Fetches the latest GitHub release from the resolved feed, applies session snooze rules, and builds the initial update prompt.
  - Keeps automatic prompt policy separate from the install pipeline.
  - Publishes initial automatic-check completion and current-version update availability so cold-launch UI can wait behind available updates.
- `Core/Services/AppUpdateLogic.swift`
  - Pure update release parsing, host allowlist checks, version normalization/comparison, and asset classification.
- `Core/Services/UpdateFeedConfig.swift`
  - Defines the tracked GitHub release feed plus the optional local override resolver used by update checks.
- `Core/Services/UpdatePromptPresenting.swift`
  - Small UI presentation seam used so update-check behavior stays testable and decoupled from prompt-window ownership.
- `Core/Services/AccessibilityAccessRequester.swift`
  - Single owner of the macOS Accessibility request, the all-apps access check that completes the onboarding step, and the System Settings link.
- `Core/Services/AccessibilityRecentRequests.swift`
  - Reads the macOS Recently Requested list so the Accessibility guide knows whether KeyVox is in the System Settings add menu.
- `Core/Services/AppProcessTerminator.swift`
  - Centralized immediate-termination helper used only after updater install handoff or self-move relaunch handoff has been confirmed.
- `Core/Services/Paste/PasteService.swift`
  - Host paste orchestrator that snapshots the clipboard, attempts Accessibility insertion first, coordinates menu fallback second, and restores or recovers clipboard state afterward.
- `Core/Services/Paste/Accessibility/*`
  - Focused AX inspection/live-session/injection helpers plus exact-target authorization for direct insertion and latest-insertion replacement.
- `Core/Services/Paste/MenuFallback/*`
  - Menu-driven paste execution, scanning, verification, delivery checks, and warmup/fallback coordination.
- `Core/Services/Paste/Clipboard/*`
  - Clipboard snapshot, read-tracking, and failure-recovery helpers that preserve clipboard fidelity during paste attempts.
- `Core/Services/Paste/Heuristics/*`
  - Leading-capitalization, spacing, and dictionary-casing helpers that keep insertion behavior deterministic across targets.
- `Core/Services/Paste/Pipeline/*`
  - Shared paste execution models and policy helpers used to keep decision logic pure and testable.
- `Core/Services/AppUpdate/AppReleaseInfo.swift`
  - Canonical updater release and manifest metadata models.
- `Core/Services/AppUpdate/AppUpdateCoordinator.swift`
  - UI-facing updater state machine for release refresh, download, verification, install handoff, and post-update notice state.
- `Core/Services/AppUpdate/AppUpdateState.swift`
  - Canonical updater state/error modeling shared by the coordinator and updater views.
- `Core/Services/AppUpdate/AppUpdateManifestLoader.swift`
  - Downloads and decodes the manifest asset referenced by the selected release.
- `Core/Services/AppUpdate/AppUpdateDownloadService.swift`
  - URLSession-based zip download orchestration and staged file delivery.
- `Core/Services/AppUpdate/AppUpdateDownloadDelegate.swift`
  - Download delegate bridge for progress callbacks and completion handling.
- `Core/Services/AppUpdate/AppUpdateChecksumVerifier.swift`
  - SHA-256 verification for downloaded updater archives.
- `Core/Services/AppUpdate/AppUpdateArchiveExtractor.swift`
  - Zip extraction into updater-managed staging directories.
- `Core/Services/AppUpdate/AppUpdateBundleVerifier.swift`
  - Bundle structure, bundle identifier/version, codesign, Team ID, and Gatekeeper verification for staged update apps.
- `Core/Services/AppUpdate/AppUpdateInstallLauncher.swift`
  - Launches `Resources/updater.sh`, stages post-update notice state, and terminates the app only after install handoff is confirmed.
- `Core/Services/AppUpdate/AppUpdateApplicationsPrereflight.swift`
  - `/Applications` prerequisite handling, including self-copy-and-relaunch before resuming install.
- `Core/Services/AppUpdate/AppUpdateLaunchNoticeService.swift`
  - Launch-time resolution of the one-time “updated” notice after successful installs.
- `Core/Services/AppUpdate/AppUpdateCleanupService.swift`
  - Startup cleanup for updater staging artifacts and deferred backup removal.
- `Core/Services/AppUpdate/AppUpdatePaths.swift`
  - Centralized release staging, zip, extract, and cleanup path construction.

- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperService.swift`
  - Loads the rooted Whisper model path from Application Support and runs inference.
  - Defaults to automatic language detection and uses the shared paragraph chunker/post-processing contracts.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperService+Language.swift`
  - Validates app selections against `WhisperBaseLanguageCatalog` and applies the configured identifier to the loaded Whisper parameters.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperService+ModelLifecycle.swift`
  - Isolates model lifecycle helpers (`warmup`, `preloadIfNeeded`, `unloadModel`, model-path resolution), initializes model parameters with the configured language, and creates/releases the shared VAD detector with the Whisper model lifecycle.
  - Schedules one off-main warmup task through `SpeechModelLoadQueue` that loads the detector before the model, installs results only from the current warmup handle, and cancels pending warmup on unload.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperService+TranscriptionCore.swift`
  - Owns VAD gating and speech-range-aware chunk transcription, awaits any pending warmup inside the request task, applies the current language and dictionary prompt before decoding, and handles retry selection, whitespace normalization, and debug segment logging.
  - Rejects captures with no detected speech, skips chunks without speech overlap, compacts selected speech ranges, keeping short pauses as spoken and joining longer gaps with a bounded, faded slice of the source audio, and falls back to full source chunks plus decoder safeguards when VAD analysis is unavailable.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperRecordedSpeech.swift`
  - Lets the dictionary check compare wordings through `KeyVoxWhisper`.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperSpeechRangePlanner.swift`
  - Converts shared VAD timestamps into padded, bounded frame ranges and compacts those ranges for Whisper decoding.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Whisper/WhisperSegmentTextAssembler.swift`
  - Assembles each Whisper chunk off the main actor, passing the detected language into conservative continuation-name analysis and casing repair backed by an immutable pronunciation lookup snapshot.
- `Packages/KeyVoxWhisper/Sources/KeyVoxWhisper/`
  - Owns the low-level Whisper context, request parameters and snapshots, segments, language metadata, compute policy, and encoder configuration while consuming the shared speech runtime from `KeyVoxVoiceActivity`.
  - `Wordings/` compares other wordings for a part of a transcription with the recording the model still holds, and keeps what the decoder answered during the transcription for that.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationLanguage.swift`
  - Shared stable language-code value with an explicit Auto Detect identifier.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/DictationLanguageDisplayNameFormatter.swift`
  - Produces localized language display names for platform settings surfaces, starting each with a capital letter because they stand alone in pickers and lists.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Transcription/WhisperBaseLanguageCatalog.swift`
  - Derives the Whisper Base picker options from `KeyVoxWhisper.WhisperLanguage` so platform apps do not duplicate language lists.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/ParakeetService.swift`
  - Parakeet provider service root that owns request state and delegates lifecycle/transcription behavior across split extension files.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/ParakeetService+ModelLifecycle.swift`
  - Owns model warmup/preload/unload behavior and Parakeet instance management.
  - Schedules the VAD analyzer load through `SpeechModelLoadQueue` during warmup and cancels it on unload.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/SpeechModelLoadQueue.swift`
  - Runs blocking VAD-detector and Whisper model loads one at a time on a dedicated serial queue off the main actor.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/ParakeetService+TranscriptionCore.swift`
  - Awaits the warmed shared VAD analyzer, rejects a whole capture when no speech is detected, passes detected speech segments to the chunker, and otherwise preserves the original chunk audio for Parakeet decoding.
  - Owns chunk transcription flow, prompt assignment, whitespace shaping, and provider-specific result handling.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/ParakeetService+Backend.swift`
  - Adapts `ParakeetService` to the package's backend contract while retaining Core ML as the Mac runtime.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Services/Parakeet/ParakeetRecordedSpeech.swift`
  - Lets the dictionary check compare wordings through `KeyVoxParakeet`.
- `Packages/KeyVoxParakeet/Sources/KeyVoxParakeet/`
  - Low-level Parakeet runtime package: public backend seam, Core ML backend, model loading, vocabulary management, decode loop, and result models.
  - `Wordings/` and `ParakeetCoreMLBackend+Wordings.swift` compare other wordings for a part of a transcription with the recording the runtime still holds.

### Post-Processing (`Packages/KeyVoxCore/Transcription` + `Packages/KeyVoxCore/Normalization` + `Packages/KeyVoxCore/Language` + `Packages/KeyVoxCore/Lists`)

- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryMatcher.swift`
  - Orchestrates dictionary matching flow and delegates tokenizer/candidate/split-join/overlap helpers.
  - Compiles only the supplied dictionary entries into the deterministic matching index.
  - Maintains a domain-indexed email dictionary for spoken/literal email recovery.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryEntryIndex.swift`
  - Holds the compiled entries of one token count and finds them by phrase, sound, stylized fallback sound, first token, or last token, always in dictionary order.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryLongEntryIndex.swift`
  - Holds the entries with more words than scoring compares and finds them by the sounds of their first two words, longest first.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryEntrySymbols.swift`
  - Reads the symbols an entry is written with and decides which of them the text must have before the entry may replace it.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryEntryPositions.swift`
  - Compact storage for the entry positions that share a lookup key.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryInitialEntries.swift`
  - Defines `KeyVox` as the single ordinary entry available for platform-owned fresh-install seeding.
  - Does not participate automatically in matching or prompts; the entry must exist in the supplied user dictionary.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryHintPromptBuilder.swift`
  - Builds bounded provider prompt text only from the visible entries supplied by the user dictionary.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/EmailAddressNormalizer.swift`
  - Shared non-dictionary email literal cleanup (casing, punctuation spacing, sentence-boundary repair, ellipsis normalization).
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/WebsiteNormalizer.swift`
  - Shared website/domain helper for compact-domain detection, leading-domain normalization, and standalone website checks.
  - Used by list marker parsing/detection and dictionary email normalization to keep website rules centralized.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/Math/`
  - Shared deterministic math normalizer split across core, pattern, protected-range, exponent, and spelled-out-operand helpers.
  - Converts high-confidence spoken math into symbol form before list parsing while preserving non-math structures and protected spans.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/ColonNormalizer.swift`
  - Provides spoken-colon normalization before list detection to stabilize `label colon value` phrasing into deterministic punctuation.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/CharacterSpamNormalizer.swift`
  - A model-noise guard that trims extreme repeated-character runs before downstream punctuation/capitalization finishing passes.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/AsteriskCensorshipArtifactNormalizer.swift`
  - A targeted provider-artifact guard that restores observed leading-f asterisk censorship patterns before downstream cleanup.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/ThousandsGroupingNormalizer.swift`
  - Normalizes spoken quantity forms before math parsing and adds grouping separators to quantity-style four-digit numerals later while preserving year-like references and protected date/version/phone shapes.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/PlatformNumericTextProtection.swift`
  - Uses Apple's date and address detectors behind the shared numeric-protection boundary so normalization preserves recognized spans.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/SpelledOutNumberParser.swift`
  - Centralizes spelled-number parsing shared by date and math normalization.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/FileTypes/`
  - Loads the packaged `mime-db.json` registry and protects recognized file extensions during sentence capitalization.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Audio/SpeechAudioFileLoading.swift`
  - Routes Mac audio-file loading through the AVFoundation implementation and returns mono 16 kHz inference samples.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Support/KeyVoxCoreResources.swift`
  - Centralizes access to packaged file-type data through the default SwiftPM bundle, with a one-time host configuration seam.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/DateNormalizer.swift`
  - Late cleanup pass for spoken date forms after time normalization and before final email/website/numeric finishing.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/TerminalPunctuationNormalizer.swift`
  - Handles spoken punctuation commands and terminal-time punctuation completion near the end of post-processing.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Normalization/AllCapsOverrideNormalizer.swift`
  - Final-stage output override that forces uppercase while preserving prior list/email/website/time formatting.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Email/DictionaryEmailEntry.swift`
  - Canonical email entry model and sanitizer for dictionary phrases that are valid email addresses.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Email/DictionaryMatcher+EmailDomainResolution.swift`
  - Domain candidate extraction and fuzzy-domain disambiguation helpers for dictionary email matching.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Email/DictionaryMatcher+EmailNormalization.swift`
  - Detects spoken (`name at domain`), compact (`nameatdomain`), and literal email candidates and rewrites them using dictionary-backed resolution.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Email/DictionaryMatcher+EmailParsing.swift`
  - Shared local/domain normalization and attached-list-marker parsing helpers used by email normalization/resolution.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Email/DictionaryMatcher+EmailResolution.swift`
  - Resolves spoken/literal/standalone dictionary email candidates and local-part ambiguity via deterministic guards.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryMatcher+Tokenizer.swift`
  - Token extraction and range construction helpers used by matcher runtime.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+StandardEvaluation.swift`
  - Orchestrates standard 1-4 token evaluation, final ambiguity checks, suffix resolution, and replacement construction.
  - Rejects non-exact single-token replacements for tokens tagged as pronouns.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+StandardCandidateShortlist.swift`
  - Picks the entries standard scoring can accept for a window, using the same `ReplacementScorer` similarity and `minimumPhoneticSimilarity` that scoring requires, so entries that could never be scored are skipped without changing the result.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+StandardCandidateScoring.swift`
  - Selects and scores standard dictionary candidates, including candidate-relative trailing forms and direct-exact preference.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+StandardSingleTokenEvaluation.swift`
  - Applies single-token contextual safety gates and common-word peer-support decisions.
  - Scores text similarity against the observed form selected during candidate scoring.
  - Rejects a candidate that fails single-token pronunciation evidence.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+StandardThresholdEvaluation.swift`
  - Calculates baseline and evidence-adjusted thresholds for standard single- and two-token candidates.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+LongEntryEvaluation.swift`
  - Matches long entries word for word, by spelling or by the same sound, including a possessive ending.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+NumericEvaluation.swift`
  - Checks numeric alignment between observed forms and standard candidates.
  - For entries without numeric tokens, rejects an observed number aligned to a different entry number, and lets a number stand in for an entry word only as a cardinal that does not count what follows (no ordinal, no plurality-only difference in the window, no plural noun right after it); an ordinal matches only an entry word naming the same ordinal.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryNumericMatching.swift`
  - Builds phrase variants and tracks the source of each numeric token for dictionary matching.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/DictionaryNumericTokens.swift`
  - Shares digit, ordinal and cardinal recognition and spelling variants between the matcher and encoder.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/StandardEvaluationPolicy.swift`
  - Owns the shared constants used across standard candidate scoring and safety evaluation.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+MergedTokenEvaluation.swift`
  - Merged-token recovery path for compact spoken forms that collapse multi-token dictionary entries.
  - Requires the observed token's lexicon pronunciation to equal the joined candidate-token pronunciations when every pronunciation is available; missing pronunciation data is permissive.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/DictionaryMatcher+ThreeTokenEvaluation.swift`
  - Three-token-specific recovery paths (middle-initial and compressed-tail patterns).
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/Helpers/DictionaryMatcher+EvaluationStylizedHelpers.swift`
  - Provides stylized-token evidence and fallback-phonetic helpers used by standard/split-join evaluators.
  - Treats sentence punctuation as a boundary for adjacent-titlecase safety checks, preserving protection for phrase-like names without blocking app-brand aliases followed by a new sentence.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/Helpers/DictionaryMatcher+EvaluationSuffixHelpers.swift`
  - Implements possessive/plural form generation and suffix inference helpers used by evaluators.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/Helpers/DictionaryMatcher+EvaluationEvidenceHelpers.swift`
  - Contains split-tail consumption and token-alignment evidence helpers for deterministic scoring boosts.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/Helpers/DictionaryMatcher+SpelledUppercaseGuard.swift`
  - Owns shared phonetic validation for uppercase letter sequences across dictionary evaluation paths.
  - Accepts pronunciation-equivalent sequences while rejecting candidates whose uppercase sequence has different phonetic evidence.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/Helpers/DictionaryMatcher+WrittenSymbols.swift`
  - Checks an entry's symbols and apostrophes against the text for every evaluation path, and builds every replacement so that written symbols are not repeated.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/Helpers/DictionaryMatcher+SentenceWords.swift`
  - Tells the words that hold a sentence together, and the article of the noun behind some words, for the spelling and the sound rules.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/Helpers/DictionaryMatcher+SingleTokenPronunciationEvidence.swift`
  - Owns the pronunciation check for single-token replacements: a known observed form must share the entry's lexicon pronunciation, and when only the full inflected word has a pronunciation, it may only append `StandardEvaluationPolicy.inflectionSuffixPhonemeCount` phonemes to the entry's pronunciation.
  - Missing pronunciation data for the entry or the observed word is permissive.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/Helpers/DictionaryMatcher+AlignedPhoneticEvidence.swift`
  - Owns the per-token sound check for multi-token standard candidates: every observed token that differs from its aligned entry token must meet `ReplacementScorer.minimumPhoneticSimilarity` on its own, so a shared phrase tail cannot carry an unrelated head.
  - When both tokens are lexicon words with different pronunciations, accepts the pair only when the pronunciations share the same consonant phonemes and the spellings meet `StandardEvaluationPolicy.vowelDriftSpellingSimilarityMinimum` under transposition-aware spelling similarity. An observed word whose pronunciation is the entry word's plus one ending sound counts as the entry word, and a number word may name the entry word's ordinal the same way.
  - Owns `pronunciation(_:addsOneEndingSoundTo:)`, the shared one-ending-sound check also used for ordinals in numeric evaluation.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/SplitJoin/DictionaryMatcher+ExactMultiTokenJoin.swift`
  - Owns exact three- and four-token joins into a canonical entry with fewer tokens, requiring every entry token to be spelled exactly by consecutive observed tokens that cover the whole window.
  - Defers dotted-domain protection to the shared split-join domain guard before proposing a replacement.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/SplitJoin/DictionaryMatcher+SplitJoinScoring.swift`
  - Split-token to single-entry scoring and acceptance path with plural/possessive handling.
  - Scores every one-token entry, because no minimum similarity limits a joined score and the runner-up decides ambiguity.
  - Promotes plural-tail split joins to possessive output when guarded possessive context is present.
  - Rejects fuzzy joins across sentence or clause punctuation unless an exact joined dictionary form exists, skips candidates already matched exactly by either token, requires minimum phonetic length before anchored stylized tails pass on phonetic similarity alone, and exempts exact joined forms from fuzzy stylized plural rejection.
  - Requires the spoken letter's pronunciation evidence before a letter-and-word pair may join into an entry.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/SplitJoin/DictionaryMatcher+SplitJoinForms.swift`
  - Split-join observed-form generation and replacement-suffix normalization helpers.
  - Generates possessive joins for short stems when the joined form matches a single-token entry exactly.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/Evaluation/SplitJoin/DictionaryMatcher+SplitJoinGuards.swift`
  - Split-join guard heuristics (domain-shape suppression, anchoring checks, possessive-sound inference).
  - Requires noun-following context for possessive split-join inference to limit false positives.
  - Detects two-token windows separated by sentence or clause punctuation plus whitespace; dotted forms without whitespace are not boundaries.
  - Requires a spoken letter's lexicon pronunciation to equal the entry part before the spoken word when both exist.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/DictionaryMatcher+SoundMatching.swift`
  - Proposes entries for words that sound like them, from the words no other rule corrects, and only in English text.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/SoundMatchPolicy.swift`
  - Owns how close words must sound to an entry, by what is known about them and how many phonemes they have.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/DictionarySoundIndex.swift`
  - Holds how the entries sound and the words they are written with, worked out once when the dictionary changes.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/SoundMatchWord.swift`
  - What sound matching knows about one word of the text.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/SoundMatchText.swift`
  - The words of a text as sound matching reads them, and how much of it a match may take.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/SoundMatchWordReader.swift`
  - Reads how each word was said and written, how well known it is, and what joins it to the word before it.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/FamiliarNames.swift`
  - The names speech engines write right, from the bundled capitalized spellings.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/SoundMatchRequirement.swift`
  - How close some words must sound to an entry, by how well known they are.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/SoundWindow.swift`
  - Decides whether consecutive words sound enough like their closest entry.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/SoundWindow+Closest.swift`
  - Finds the closest entry, and keeps plural and possessive endings.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/SoundWindow+Meaning.swift`
  - Keeps words that say something themselves, and asks more of words that look like it.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/DictionaryRecordingCheck.swift`
  - Compares dictionary entries with the recording of a chunk while the speech engine still holds it, and returns the chunk's text with the entries it adds and what the matcher has to know later.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/RecordingCheckPolicy.swift`
  - Owns the weights for each engine, the least evidence for a change, and how many entries are compared and how often the engine may run for them.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/DictionaryMatcher+RecordingCandidates.swift`
  - Proposes what to compare: the matcher's own changes of words, and entries that sound somewhat like other words.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/SoundWindow+RecordingCandidate.swift`
  - How much like an entry some heard words have to sound to be compared.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/RecordingCheckCandidate.swift`
  - One entry in place of some words, and how much speaks for it.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/RecordingCheckDecision.swift`
  - Chooses the entries to add and the changes to refuse.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/DictionaryCheckFindings.swift`
  - Carries the refusals and the settled texts of the chunks to the cleanup that runs later.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/DictionarySettledText.swift`
  - The changes that are left for the matcher in a checked text, and how those of several chunks join into one text.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/DictionaryMatcher+SettledText.swift`
  - Takes over the changes of checked chunks, after a look at the words where two of them meet inside a sentence.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/DictionaryRefusals.swift`
  - Finds the refused places again in a later text, by their words and neighbors.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/RecordedSpeech.swift`
  - What the check needs from a speech engine.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/RecordingCheck/RecordedTextAlignment.swift`
  - Finds a part of the text in the engine's own text, which has other spaces and capitals.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/SoundMatching/LongWord.swift`
  - Tells a long word from another of the same family, for both the spelling and the sound rules.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryMatcher+OverlapResolver.swift`
  - Deterministic overlap pruning with confidence-first ordering.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/DictionaryTextNormalization.swift`
  - Shared phrase/token normalization used by dictionary matching and pronunciation lexicon loading, and the key that tells saved entries apart.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryStore.swift`
  - Persistent custom dictionary storage, validation, and backup recovery.
  - Exposes the shared dictionary hint prompt builder for the entries present in persisted user storage and settings UI.
  - Exposes warning-clear helper for settings lifecycle cleanup.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/Dictionary/DictionaryEntry.swift`
  - Canonical dictionary entry model.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/PronunciationLexicon.swift`
  - Loads bundled pronunciation signatures and curated common-word safety list from `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/`.
  - Knows the words without a signature and those in everyday use through `PronunciationWordList`, which searches their mapped files.
  - Reads the signatures through `PronunciationTable`, and parses the file line by line only when a line is not already in lookup form.
  - Exposes an immutable, sendable pronunciation lookup snapshot for CPU-bound work outside the main actor.
  - Owns `phonemeSeparator`, the separator used inside each lexicon pronunciation.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/PronunciationTable.swift`
  - Indexes the mapped signature file by word, holding only line offsets in memory, and declines files with lines that need parsing.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/WordPronouncer.swift`
  - Gives the phonemes of a written word, from the lexicon first and the letter-to-sound rules otherwise, and the likely readings of a dictionary entry.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/LetterSoundRules.swift`
  - Loads the letter-to-sound rules and applies the widest one that fits each letter.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/SoundAlikeIndex.swift`
  - Finds the phrases that sound most like something heard, and how close the next one is.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/SoundDifference.swift`
  - Two pronunciations side by side, sound by sound, and what each difference costs.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/SpokenConsonants.swift`
  - The consonants of a run of phonemes, without the differences that are easily misheard.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/PhonemeAlignment.swift`, `PhonemeCosts.swift`, `Phoneme.swift`
  - Cost of hearing one run of phonemes as several others at once, and the quick check that rules most of them out.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/WordEnding.swift`, `WrittenWordParts.swift`
  - Plural and possessive endings as written and said, the verbs a word is a form of, and the parts that capitals and digits split a word into.
- `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/PhoneticEncoder.swift`
  - Uses lexicon lookups first, then deterministic fallback encoding for unknown words.
  - Extracts the consonant phonemes of a lexicon pronunciation with the same vowel classification its signatures use, keeping a consonant carried inside a vowel symbol such as an r-colored vowel.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/ReplacementScorer.swift`
  - Centralizes score weights, thresholds, ambiguity margin, and similarity math, including a transposition-aware spelling similarity.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Language/ShortASCIIEditDistance.swift`
  - Bit-parallel Levenshtein distance for short ASCII texts, used by `ReplacementScorer`; any other text uses the scorer's general calculation.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListFormattingEngine.swift`
  - Applies conservative numeric list formatting only when reliable list patterns are detected.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListPatternDetector.swift`
  - Detects monotonic list markers (digits + locale-aware spoken number cues) with false-positive guards.
  - Keeps prose before the first marker as the lead-in; everything spoken after the last marker belongs to the last item, so no list end is detected.
  - Cleans each item through `ListItemConnectorTrimmer` and capitalizes it through `ListTextCapitalizer`.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListItemConnectorTrimmer.swift`
  - Removes a joining word left at the start or end of a list item, found by its word role in the dictation language rather than by listed words; text in a language without word roles keeps its edges as spoken.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListTextCapitalizer.swift`
  - Capitalizes the start of a list item, delegating leading domain-token lowercasing to `WebsiteNormalizer` and keeping a first word with stylized capitals as spelled.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListPatternMarkerParser.swift`
  - Parses spoken/typed marker tokens into canonical marker metadata used by list detection.
  - Handles markers attached to domains, spoken `to` as list marker 2 in email-list shapes, and time-component false-positive suppression.
  - Caches localized number parsing results, including non-number results, by locale and token in a bounded cache that is cleared when it reaches its entry limit.
  - Checks whether the text between two markers is one spelled-out number only while it is short enough to be one (`maximumSpelledIntegerLength`), so long dictations neither parse nor cache long passages.
  - Uses `WebsiteNormalizer` for domain-token heuristics to avoid duplicated website regex logic.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListPatternRunSelector.swift`
  - Selects best monotonic list run and enforces confidence guards before formatting.
  - Treats one word repeated before every marker in the run as a label: the spoken number-label word is removed with its markers, and any other repeated label leaves the dictation unformatted.
  - Limits how many sentences may sit between adjacent markers, except between markers that each open a sentence and are followed by their delimiter; word and character limits apply to every pair.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListPatternMarker.swift`
  - Shared marker model for parser/detector/run-selection helpers.
  - `labelStart` records where a marker's spoken label begins so the detector ends each item before the next label; `ListPatternMarkerBounds` owns the shared preceding-word lookup.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListRenderer.swift`
  - Renders detected lists as multiline (`1. ...`) or single-line inline (`1. ...; 2. ...`) based on target context.
- `Packages/KeyVoxCore/Sources/KeyVoxCore/Lists/ListFormattingTypes.swift`
  - Shared types for list render mode and detected list segments/items.
- `Tools/Pronunciation/build_lexicon.sh`
  - Maintainer pipeline for pinned-source regeneration of the lexicon, common-word, and letter-to-sound resources.
  - Enforces row targets and writes package-owned outputs under `Packages/KeyVoxLinguistics/Sources/KeyVoxPronunciation/Resources/Pronunciation/`, including `sources.lock.json`.

### Update UI (`Views/UpdatePromptOverlay.swift` + `Views/Updates` + `Views/Components`)

- `Views/Components/AppActionButton.swift`
  - Shared capsule-styled primary/secondary/destructive button used across updater, settings prompt, and onboarding confirmation surfaces.
- `Views/Components/UIComponents.swift`
  - Shared app typography, blur wrapper, and generic progress presentation primitives used across macOS surfaces.
- `Views/UpdatePromptOverlay.swift`
  - Lightweight update prompt shown before entering the dedicated updater window.
  - Owns prompt-window centering through `UpdatePromptManager`.
- `Views/Updates/UpdateWindowView.swift`
  - Dedicated updater window shell with dynamic height reporting and explicit drag region.
- `Views/Updates/UpdateHeaderCard.swift`
  - Current version / target version / state summary card for the updater window.
- `Views/Updates/UpdateProgressCard.swift`
  - Download/install progress card and byte-count presentation.
- `Views/Updates/UpdateReleaseNotesCard.swift`
  - Scrollable release-notes card used when the fetched release exposes summary/body text.
- `Views/Updates/UpdateApplicationsRequirementCard.swift`
  - `/Applications` prerequisite card shown before self-move and relaunch.
- `Views/Updates/UpdateFailureCard.swift`
  - Failure presentation card for updater pipeline errors.
- `Views/Updates/PostUpdateNoticeView.swift`
  - Final post-update notice window shown after successful installs.
- `Views/Components/AppUpdateProgressBar.swift`
  - Updater-specific progress bar component used inside updater progress UI.
- `Views/Components/SettingsLastTranscriptionCard.swift`
  - Home-tab card that surfaces the most recent successful transcription persisted by the host app.

### Release Tooling (`build/`)

- `build/build_release.sh`
  - Maintainer packaging helper for exported release apps.
  - Verifies a signed/notarized exported `.app`, creates `Release/KeyVox-<version>.zip`, and writes `Release/keyvox-update-manifest.json`.
- `build/build_dmg.sh`
  - Maintainer DMG packaging script for manual-install distribution artifacts.
- `Tools/Pronunciation/train_g2p.sh`
  - Build-time Phonetisaurus/OpenFst G2P generation for OOV pronunciation candidates used when regenerating package-owned pronunciation resources.
- `Tools/Pronunciation/train_letter_sounds.py`
  - Learns the letter-to-sound rules from the lexicon's phoneme rows, without rows that match the exclusion list.
- `Tools/FirstNames/write_first_names.py`
  - Writes the common first names `KeyVoxLinguistics` bundles from the pinned census files.
- `Tools/Pronunciation/verify_licenses.sh`
  - Enforces allowed-source and attribution policy before distribution.
- `Tools/Pronunciation/benchmarks/run_quality_gates.sh`
  - Enforces coverage/hit-rate/false-positive/latency thresholds using benchmark fixtures.
- `Tools/Pronunciation/benchmarks/evaluate_matcher.swift`
  - Thin benchmark CLI entrypoint (`@main`) that delegates to modular evaluator helpers.
- `Tools/Pronunciation/benchmarks/evaluate/EvaluateMatcherCore.swift`
  - Offline matcher core used by pronunciation benchmark quality evaluation.
- `Tools/Pronunciation/benchmarks/evaluate/EvaluateBenchmarkIO.swift`
  - Benchmark fixture loading and shared parsing/stat helper functions.
- `Tools/Pronunciation/benchmarks/evaluate/EvaluateBenchmarkRunner.swift`
  - End-to-end metric computation and main execution wrapper.
- `Tools/ExploreAX.swift`
  - Single-app (frontmost) Accessibility tree and candidate diagnostics for paste verification troubleshooting.
- `Tools/ExploreAXApps.swift`
  - Multi-app Accessibility scanner for comparing AX candidate quality across running apps.
- `Tools/ObservePasteAXNotifications.swift`
  - Captures AX notifications for focused targets during paste debugging.
- `Tools/ExplorePasteSignal.sh`
  - Repeatable shell harness for probing paste signal behavior and AX fallback timing.
- `Tools/README.md`
  - Maintainer/contributor guide for all scripts in `Tools/`.
- `Core/Services/Paste/PasteService.swift`
  - Orchestrates paste pipeline (dictionary-aware leading-cap normalization, smart leading/trailing separation, adjacent punctuation composition, AX injection, menu fallback, recovery, clipboard restore).
  - Applies trailing-separator composition after punctuation composition using the following character captured from the retained AX target, and remembers an insertion only when the complete payload was delivered.
  - Determines preferred list render mode from focused AX role for single-line graceful fallback.
  - Accepts an optional main-actor completion that runs after the asynchronous insertion path finishes its recovery or clipboard-restore step, and immediately for empty text.
- `Core/Services/Paste/Clipboard/PasteFailureRecoveryCoordinator.swift`
  - Manages active paste-failure recovery session lifecycle, timers, and Command-V detection.
  - Routes Command-V from its own key monitors and from `KeyboardMonitor.commandVPressedSignal` through one debounced handler that acts only while recovery is active.
- `Core/Services/Paste/Accessibility/PasteAXInspector.swift`
  - Shared AX inspection helpers used by composition, injection, and fallback verification, including the character following the selected span and guarded selection expansion for punctuation replacement.
  - Treats a newline reported immediately after the caret as authoritative range evidence; the trailing-value newline fallback applies only when the range after the caret is not a newline.
- `Core/Services/Paste/Accessibility/PasteCaretText.swift`
  - Passes on an editor's complete text around the caret when it is short and only the nearby part of a large document, except where a link could start at the caret, and answers the newline checks without copying the document.
- `Core/Services/Paste/Accessibility/PasteAccessibilityInjector.swift`
  - Direct AX selected-text insertion path with outcome classification.
  - Routes self-targeted AX writes through a bounded main-thread hop so local AppKit text fields can be updated without an unbounded cross-thread `main.sync`.
- `Core/Services/Paste/Accessibility/PasteUntouchedInsertionAuthorizer.swift`
  - Owns the current latest-insertion authorization lifecycle and invalidates it whenever the live app or AX context no longer matches.
  - Advances authorization after successful replacement only when the replacement remains in the original PID, element, and start location.
- `Core/Services/Paste/Accessibility/PasteUntouchedInsertionToken.swift`
  - Persists the exact PID, AX element, target range, and selection snapshot authorized for latest-insertion replacement.
  - Invalidates replacement eligibility when the current app, focus target, replacement range, or selection no longer matches.
- `Core/Services/Paste/MenuFallback/PasteMenuFallbackExecutor.swift`
  - Orchestrates menu fallback execution and verification decisions.
  - Coordinates AX snapshot verification, undo-state fallback checks, live AX session verification, and the delivery check.
  - Remembers the focused element and processes whose wait for late text elements found none, so repeated pastes there search once without waiting.
  - Makes up for a skipped wait after a paste that nothing else confirmed, before it counts as unverified.
- `Core/Services/Paste/MenuFallback/PasteDeliveryCheck.swift`
  - Decides from clipboard reads and keyboard focus whether a paste arrived in content that shows no readable text, and rules out insertions that cannot have happened.
- `Core/Services/Paste/MenuFallback/PasteInsertionComparator.swift`
  - Compares a text element before and after a paste for the expected payload or a structural change, and recognizes a field that dropped most of the text.
- `Core/Services/Paste/MenuFallback/PasteTerminalInputMonitor.swift`
  - Watches during a paste whether a terminal app passes the text on to one of its sessions.
- `Core/Services/Paste/MenuFallback/PasteTerminalSessionReader.swift`
  - Finds the pseudoterminals a terminal app or its helpers hold and reads how much passes through them.
- `Core/Services/Paste/MenuFallback/PasteTerminalSessionState.swift`
  - One look at a terminal session: bytes handled by the app and when a program last read or wrote.
- `Core/Services/Paste/MenuFallback/PasteMenuFallbackCoordinator.swift`
  - Coordinates menu-fallback decision flow from `PasteService` and computes fallback result flags.
  - Owns first-success warmup suppression bookkeeping, which applies only when no delivery check could run, and menu fallback transport normalization.
  - Separates leading and trailing spaces from the clipboard payload; leading spaces share the ordered keyboard-event paste sequence, while trailing spaces are typed only after verified paste completion, retried once on delivery failure, and withheld for unverified trusted results.
  - Binds live AX value-change verification to runtime frontmost PID with captured target fallback.
- `Core/Services/Paste/MenuFallback/PasteMenuScanner.swift`
  - Encapsulates menu traversal/discovery for Paste and Undo menu items.
  - Keeps AX identifier/shortcut/title matching and menu-item attribute readers.
- `Core/Services/Paste/Accessibility/PasteAXLiveSession.swift`
  - Encapsulates AXObserver lifecycle used for live mutation verification during menu fallback.
- `Core/Services/Paste/Accessibility/PasteAXTreeWalk.swift`
  - Bounded breadth-first walk over an accessibility tree that visits each element once, shared by the text element search and the focus reader.
- `Core/Services/Paste/Accessibility/PasteTargetFocusReader.swift`
  - Classifies the focused target as readable text, a hidden input field, a page with visible text fields, or a drawn surface, and knows how many clipboard reads its paste takes.
- `Core/Services/Paste/Accessibility/PasteFieldVisibility.swift`
  - Tells a field that shows its own text from the hidden one an editor uses to collect keyboard input.
- `Core/Services/Paste/Clipboard/PasteClipboardReadSession.swift`
  - Offers the text already on the clipboard as a promise to count reads by the target app and by others, then puts the plain text back.
- `Core/Services/Paste/Clipboard/PasteClipboardSnapshot.swift`
  - Full-fidelity clipboard snapshot capture/restore utilities.
- `Core/Services/Paste/Composition/PasteCapitalizationCoordinator.swift`
  - Resolves macOS Accessibility and recent-insertion fallback context before delegating leading-capitalization policy to `KeyVoxTextComposition`.
  - Supplies the Mac-specific dictionary casing preservation decision without owning shared capitalization rules.
- `Core/Services/Paste/Heuristics/PasteDictionaryCasingStore.swift`
  - Reads the persisted macOS dictionary snapshot to preserve exact leading phrase casing during paste-time normalization.
- `Core/Services/Paste/Composition/PasteSpacingCoordinator.swift`
  - Resolves selection, caret, Accessibility, and recent-insertion fallback context before delegating leading-separator policy to `KeyVoxTextComposition`.
- `Core/Services/Paste/Composition/PasteTerminalPunctuationCoordinator.swift`
  - Resolves punctuation and returns the same retained AX target plus its following character for trailing-separator composition; selection expansion happens immediately before insertion and failed expansion falls back to preserving the existing punctuation.
- `Packages/KeyVoxTextComposition/Sources/KeyVoxTextComposition/`
  - Owns deterministic capitalization, leading spacing, quotation-mark classification, sentence-boundary, adjacent terminal-punctuation, and trailing-separator policy shared by macOS and iOS.
  - `TextCompositionPolicy.composeForInsertion` returns one `TextCompositionResult` containing finalized text plus any required following-code-point deletion, keeping the mutation decision separate from host execution.
  - `LeadingDateCapitalizationPolicy` uses `CalendarDatePrefixDetector` to preserve calendar-date capitalization, while `URLShapeDetector` uses syntax-based link-prefix recognition without a language-specific domain list.
  - `TerminalPunctuationCompositionPolicy` preserves supported non-quote following punctuation by stripping an incoming model period, deduplicates a matching incoming question or exclamation mark, and signals when a differing incoming question or exclamation mark must replace the following punctuation.
  - `TrailingSeparatorCompositionPolicy` appends one space when finalized dictation would otherwise run directly into a following letter, number, or emoji; it leaves existing trailing whitespace and punctuation/symbol boundaries unchanged.
  - `TextCompositionCharacterClassifier` centralizes the emoji classification shared by leading- and trailing-separator policy.
  - Leading-separator policy uses one attaching-punctuation scalar set, which includes the ellipsis character, for both the incoming first character and the preceding character.
  - Accepts platform-neutral adjacent-text context and has no dependency on Accessibility, UIKit document proxies, clipboards, or insertion transports.
- `Core/Services/Paste/Pipeline/PastePolicies.swift`
  - Static policy helpers for list render mode and failure-recovery decisions.
- `Core/Services/Paste/Pipeline/PasteModels.swift`
  - Shared internal model/enums for paste pipeline collaborators.
- `Core/Services/UpdateFeedConfig.swift`
  - Centralized update feed owner/repo defaults.
  - Supports optional local override file at `~/Library/Application Support/KeyVox/update-feed.override.json`.
- `Core/Services/AppUpdateLogic.swift`
  - Pure helpers for release mapping, host allowlist checks, version normalization, and version comparison.
- `Core/Services/AppUpdateService.swift`
  - Fetches latest release metadata from GitHub Releases API.
  - Endpoint is composed from resolved update feed config.
  - Maps `tag_name` to app version comparison and builds a summarized release-notes preview from the release body.
  - Prefers `.dmg` `browser_download_url`, then falls back to release `html_url`.
  - Supports timer-based checks and manual checks.
  - Treats network/decoding failures as no-update for auto checks; manual checks surface an "Updates Temporarily Unavailable" prompt.
  - Triggers `UpdatePromptOverlay` through an injected prompt-presenting seam.
- `Core/Services/UpdatePromptPresenting.swift`
  - Main-actor protocol seam used to test update prompt flow without UI window dependencies.
- `Tools/UpdateFeed/configure_local_feed.sh`
  - Maintainer helper for setting, clearing, and showing the local update feed override file.
- `Tools/UpdateFeed/update-feed.override.example.json`
  - Template for local override JSON shape (the active override lives in Application Support, not in the repo).
- `Tools/Quality/check_core_coverage.sh`
  - Enforces allowlisted core-file coverage threshold from `.xcresult` using `xccov`.
- `Tools/Quality/coverage_summary.sh`
  - Emits markdown coverage summaries for CI job step output.
- `Tools/Quality/run_package_tests.sh`
  - Runs the tests of every package under `Packages/` that has any.
- `Tools/Quality/start_test_simulator.sh`
  - Starts the iOS test simulator without the system services the tests never use.
- `Tools/Quality/changed_areas.sh`
  - Maps changed file paths to the CI test suites they can affect.

### UI Layer

- `Views/StatusMenuView.swift`
  - Menu bar UI, status rendering, warning actions.
  - Routes model-missing actions to the Settings tab and triggers model download.
- `Views/Onboarding/*`
  - First-run welcome, language selection, model download, and permission setup inside the shared onboarding window.
  - `OnboardingView` owns routing, while each screen owns its presentation and `WindowManager` callbacks retain authorization-window behavior.
- `Views/AccessibilityGuide/*`
  - Panel content that walks people through allowing KeyVox: the numbered steps, a picture of the add menu, and the draggable app icon used when KeyVox is not in that menu.
- `Views/FirstDictation/*`
  - Optional first-dictation practice surfaces shown only after setup onboarding, with skip and completion reported back to `WindowManager+FirstDictationOnboarding`.
- `Views/Settings/*`
  - Split settings tabs and reusable settings components for Home, Dictionary, Style, and Settings.
  - Shared app-window styling is sourced from `Views/Components/MacAppTheme.swift`.
- `Views/Components/SettingsLastTranscriptionCard.swift`
  - Home-tab last-transcription card with persisted text display, bordered inner container, and copy action.
- `Views/Settings/SettingsView+Home.swift`
  - Home tab container with Words per week, promotion carousel, and last transcription cards; campaign selection remains owned by `PromotionCenter`.
- `Views/Settings/MacPromotionCarousel.swift`
  - Shows `PromotionCenter.campaigns` one card at a time with page dots, opening on `PromotionCenter.currentCampaign`; cards slide out of view at the Home page's column edges, keep their own heights, and the carousel resizes to the card it settles on, moving to the neighboring card when the shown one stops showing. It swipes with the trackpad on macOS 15 and later and slides to the card a dot picks on earlier systems, and shows a single campaign as a plain card.
- `Views/Settings/MacPageIndicator.swift`
  - Yellow page dots for the Mac; clicking a dot jumps to its page, with VoiceOver adjustable actions.
- `Views/Settings/MacPromotionCard.swift`
  - Renders one campaign for the Mac Home surface and opens its web button, reporting the button's use for campaigns that hide after it, and shows a close button in its corner for a `dismissible` campaign, which sinks the card toward its bottom edge and fades it before closing it; the Mac opens no app screens from promotions, so only web campaigns reach it. It does not duplicate manifest selection or eligibility rules.
- `Views/Settings/SettingsView+Dictionary.swift`
  - Dictionary tab container and English-only support footer text.
- `Views/Settings/SettingsView+DictionarySection.swift`
  - Dictionary management UI plus A-Z/Recently Added list sort toggle (hidden when no entries exist).
  - Dictionary description includes custom words, email addresses, and short phrases.
  - Primary add action is surfaced as a floating corner button from `Views/Components/DictionaryFloatingAddButton.swift`.
- `Views/Settings/DictionaryEntryList.swift`
  - Dictionary word rows with edit and delete actions, sorted for the chosen order. Re-evaluates only when the words or the order change, so other settings updates skip it even after the window is closed. Builds rows as they scroll into view on macOS 15 and later; earlier versions, VoiceOver and Switch Control get every row at once.
- `Views/Settings/SettingsView+DictationModels.swift`
  - Dictation provider selection plus install/remove/progress/error UI for model-backed providers, with the attached language row composed below the model controls.
- `Views/Settings/DictationLanguageSection.swift`
  - Standard Mac language dropdown for Whisper and disabled Auto Detect presentation with FAQ guidance for Parakeet.
- `Views/Settings/SettingsView+Style.swift`
  - Style tab with standalone Lists and Paragraphs cards backed by persisted `listFormattingEnabled` and `autoParagraphsEnabled`.
  - Always composes the KeyVox Vibes style card and drives style-picker availability from the Mac Vibes local install/access matrix.
- `Views/Settings/SettingsVibesCard.swift`
  - Style-tab KeyVox Vibes card with install/readiness status, download/repair/progress controls, the ready-state picker, and a trigger-key usage tip.
  - Copy lives in `SettingsVibesCardCopy`.
- `Views/Settings/SettingsVibesExamplesSection.swift`
  - Expandable style examples section owned by the Style-tab Vibes card.
  - Uses animated height measurement, white example text, yellow headers/chevron, and full-row selection when enabled.
  - Copy lives in `SettingsVibesExamplesCopy`.
- `Views/Settings/SettingsView+More.swift`
  - Settings tab includes Trigger Key, audio controls, system controls, developer cards, and footer actions.
  - System controls include Launch at Login and the hide-Dock-icon toggle on macOS versions where KeyVox normally has a Dock icon.
  - System section composes the Vibes AI install-management card separately from the Style-tab Vibes card.
- `Views/Settings/SettingsVibesAIInstallCard.swift`
  - System-tab Vibes AI install-management card for download, repair, delete, progress/error display, and the Vibes trigger-key interactions toggle.
  - Copy lives in `SettingsVibesAIInstallCardCopy`.
- `Views/Warnings/*`
  - Warning UI and panel orchestration for both system warnings and paste-failure recovery.
- `Views/Warnings/WarningManager.swift`
  - Owns warning panel lifecycle and paste-failure recovery panel presentation/update/dismiss.
  - Adds hover-aware auto-dismiss scheduling and animated slide/fade exit transitions.
- `Views/Warnings/PasteFailureRecoveryOverlayView.swift`
  - Paste-failure recovery view with `⌘ Cmd + V` guidance and progress bar.
- `Views/UpdatePromptOverlay.swift`
  - In-app update prompt UI.
  - Shares the standard macOS app-window theme surface through `MacAppTheme`.

## Change Tracking

- `CODEMAP.md` documents the current structure/ownership map only.
- Detailed change history should live in Git commits/PRs and release notes, not as hand-maintained per-file delta blocks.

## Persistence & Defaults

- Centralized persisted preferences owner: `App/AppSettingsStore.swift`
  - trigger binding, auto paragraphs toggle, list formatting toggle, sound enable/volume, selected microphone UID, selected Vibe, Vibes trigger-key interactions, hide Dock icon preference, onboarding completion, first-dictation completed/skipped flags, update prompt timestamps, active dictation provider, device-local Whisper language
- Shared app-owned runtime registry: `App/AppServiceRegistry.swift`
  - retains the dedicated weekly stats store/sync subsystem separately from the general iCloud settings coordinator
- Preference key catalog: `App/UserDefaultsKeys.swift`
- Paragraph style preference key: `KeyVox.AutoParagraphsEnabled`
- List formatting preference key: `KeyVox.ListFormattingEnabled`
- Selected Vibe preference key: `KeyVox.SelectedVibe`
- Vibes trigger-key interactions preference key: `KeyVox.VibesTriggerKeyInteractionsEnabled` (defaults to enabled)
- Hide Dock icon preference key: `KeyVox.HideDockIconWhenAllWindowsClosed` (defaults to disabled)
- Audio-device initialization marker: `KeyVox.HasInitializedMicrophoneDefault` (owned in `Core/AudioDeviceManager.swift`)
- Onboarding completion key: `KeyVox.HasCompletedOnboarding`
- First-dictation outcome keys:
  - `KeyVox.App.HasCompletedFirstDictation`
  - `KeyVox.App.HasSkippedFirstDictation`
- Mac Vibes intro seen key: `KeyVox.App.HasSeenKeyVoxVibesIntro`
- Last transcription cache key: `KeyVox.App.LastTranscription`
- Active provider key: `KeyVox.App.ActiveDictationProvider`
- Whisper language key: `KeyVox.App.WhisperDictationLanguage`
- Update prompt and handoff keys:
  - `KeyVox.App.UpdateAlertLastShown`
  - `KeyVox.App.UpdateAlertSnoozedUntil`
  - `KeyVox.App.PendingUpdatedVersion`
  - `KeyVox.App.PendingUpdatedVersionPreferredDisplayKey`
  - `KeyVox.App.LastAcknowledgedUpdatedVersion`
  - `KeyVox.App.ResumeUpdaterAfterApplicationsMove`
  - `KeyVox.App.ResumeUpdaterPreferredDisplayKey`
- Weekly word stats owner: `App/WeeklyWordStatsStore.swift`
  - persists a stable installation identifier plus the current-week usage snapshot and local rollover behavior
- Weekly word stats iCloud sync: `App/iCloud/WeeklyWordStatsCloudSync.swift`
  - syncs the weekly stats payload through iCloud KVS and merges same-week per-device totals deterministically
- Weekly word stats local keys:
  - `KeyVox.App.WeeklyWordStatsPayload`
  - `KeyVox.App.WeeklyWordStatsInstallationID`
- Overlay placement:
  - preferred display key: `KeyVox.RecordingOverlayPreferredDisplayKey`
  - origins by display map: `KeyVox.RecordingOverlayOriginsByDisplay`
  - legacy read-only migration key: `KeyVox.RecordingOverlayOrigin`
- iCloud per-setting modified-at keys:
  - `KeyVox.iCloud.DictionaryLastModifiedAt`
  - `KeyVox.iCloud.TriggerBindingLastModifiedAt`
  - `KeyVox.iCloud.AutoParagraphsLastModifiedAt`
  - `KeyVox.iCloud.ListFormattingLastModifiedAt`

## System / Build Facts

- Compatibility target: **macOS Ventura (13.5) and newer**
- Parakeet provider availability: **runtime-gated to macOS 14 and newer**
- Mac Vibes local rewrite GPU policy: **macOS Sequoia (15) and newer may use Metal/GPU offload; macOS Ventura/Sonoma (13.5-14.x) is CPU-only**
- App type: menu bar app (`MenuBarExtra`)
- Local model artifact name: `ggml-base.bin`
- Local Vibes AI artifact name: `qwen2.5-0.5b-instruct-q4_k_m.gguf`
- Local packages:
  - `Packages/KeyVoxCore`: extracted shared engine, packaged resources, and reusable tests
  - `Packages/KeyVoxLinguistics`: native and portable linguistic analysis with health-based routing and the separate `KeyVoxPronunciation` product
  - `Packages/KeyVoxModels`: shared model artifact metadata and file-integrity verification
  - `Packages/KeyVoxState`: shared observable-state boundary
  - `Packages/KeyVoxPromotions`: campaign manifests, eligibility, selection, and state
  - `Packages/KeyVoxVoiceActivity`: shared Silero voice-activity analysis and speech-runtime bridge
  - `Packages/KeyVoxWhisper`: local `whisper.cpp` wrapper package
  - `Packages/KeyVoxParakeet`: local Parakeet Core ML runtime package
  - `Packages/KeyVoxLocalInference`: local llama.cpp-backed rewrite inference package
  - `Packages/KeyVoxStyleRewrite`: shared style rewrite request/transform contracts and deterministic output repair
  - `Packages/KeyVoxVibesAdapters`: bundled Vibes LoRA adapter resources
