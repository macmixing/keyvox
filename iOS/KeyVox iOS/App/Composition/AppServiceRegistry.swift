import AVFAudio
import Combine
import Foundation
import UIKit
import KeyVoxCore
import KeyVoxLinguistics
import KeyVoxLocalInference
import KeyVoxPromotions
import KeyVoxStyleRewrite

@MainActor
final class AppServiceRegistry {
    static let shared = AppServiceRegistry()

    let dictionaryStore: DictionaryStore
    let settingsStore: AppSettingsStore
    let pageLookStore: PageLookStore
    let scratchStore: ScratchStore
    let clipStore: ClipStore
    let clipsKeyboardHandoff: ClipsKeyboardHandoff
    let onboardingStore: OnboardingStore
    let dictationShortcutSetupIntroController: DictationShortcutSetupIntroController
    let weeklyWordStatsStore: WeeklyWordStatsStore
    let appReviewRequestStore: AppReviewRequestStore
    let appReviewRequestCoordinator: AppReviewRequestCoordinator
    let appTabRouter: AppTabRouter
    let appHaptics: AppHaptics
    let ttsPurchaseController: TTSPurchaseController
    let keyVoxSpeakIntroController: KeyVoxSpeakIntroController
    let speakClipboardReader: SpeakClipboardReader
    let keyVoxVibesSheetController: KeyVoxVibesSheetController
    let keyVoxVibesIntroController: KeyVoxVibesIntroController
    let scratchClipsGuidanceStore: ScratchClipsGuidanceStore
    let scratchClipsIntroController: ScratchClipsIntroController
    let ttsPreviewPlayer: TTSPreviewPlayer
    let whisperService: WhisperService
    let parakeetService: ParakeetService
    let activeProviderRouter: SwitchableDictationProvider
    let ttsManager: TTSManager
    let pocketTTSModelManager: PocketTTSModelManager
    let localRewriteModelManager: LocalRewriteModelManager
    let styleRewritePipelineCoordinator: StyleRewritePipelineCoordinator
    let audioModeCoordinator: AudioModeCoordinator
    let modelManager: ModelManager
    let postProcessor: TranscriptionPostProcessor
    let keyboardBridge: KeyVoxKeyboardBridge
    let transcriptionManager: TranscriptionManager
    let iCloudSyncCoordinator: CloudSyncCoordinator
    let weeklyWordStatsCloudSync: WeeklyWordStatsCloudSync
    let sessionLiveActivityCoordinator: KeyVoxSessionLiveActivityCoordinator
    let shortcutDictationCoordinator: ShortcutDictationCoordinator
    let shortcutSpeakCoordinator: ShortcutSpeakCoordinator
    let speakAnywhereSetupPresence: SpeakAnywhereSetupPresence
    let appUpdateCoordinator: AppUpdateCoordinator
    let hingePresence: AppHingePresence
    let promotionCenter: PromotionCenter
    let urlRouter: KeyVoxURLRouter
    private var cancellables = Set<AnyCancellable>()

    private init(fileManager: FileManager = .default) {
        let dictionaryBaseDirectory = SharedPaths.dictionaryBaseDirectoryURL(fileManager: fileManager)
            ?? SharedPaths.fallbackBaseDirectoryURL(fileManager: fileManager)
        let settingsDefaults = SharedPaths.appGroupUserDefaults() ?? .standard
        let modelLocator = InstalledDictationModelLocator(
            fileManager: fileManager,
            modelsDirectoryURL: SharedPaths.modelsDirectoryURL(fileManager: fileManager)
        )
        let backgroundDownloadJobStore = ModelBackgroundDownloadJobStore(
            fileManager: fileManager,
            jobURLProvider: { SharedPaths.modelDownloadJobURL(fileManager: fileManager) }
        )
        let backgroundDownloadCoordinator = ModelBackgroundDownloadCoordinator(
            fileManager: fileManager,
            jobStore: backgroundDownloadJobStore,
            modelLocator: modelLocator
        )
        let interruptedCaptureRecoveryStore = InterruptedCaptureRecoveryStore(
            fileManager: fileManager,
            recoveryURLProvider: { SharedPaths.interruptedCaptureRecoveryURL(fileManager: fileManager) }
        )

        let dictionaryStore = DictionaryStore(
            fileManager: fileManager,
            baseDirectoryURL: dictionaryBaseDirectory
        )
        let runtimeFlags = RuntimeFlags()
        let onboardingStore = OnboardingStore(
            defaults: settingsDefaults,
            runtimeFlags: runtimeFlags,
            isProtectedDataAvailable: UIApplication.shared.isProtectedDataAvailable
        )
        let dictationShortcutSetupIntroController = DictationShortcutSetupIntroController(
            defaults: settingsDefaults
        )
        let weeklyWordStatsStore = WeeklyWordStatsStore(defaults: settingsDefaults)
        let appFirstLaunchStore = AppFirstLaunchStore(defaults: settingsDefaults)
        let appReviewRequestStore = AppReviewRequestStore(
            defaults: settingsDefaults,
            firstLaunchStore: appFirstLaunchStore
        )
        let appReviewRequestCoordinator = AppReviewRequestCoordinator(store: appReviewRequestStore)
        let appTabRouter = AppTabRouter()
        let appHaptics = AppHaptics()
        let ttsPurchaseController = TTSPurchaseController(
            defaults: settingsDefaults,
            bypassFreeSpeakLimit: runtimeFlags.bypassTTSFreeSpeakLimit
        )
        weak var pocketTTSModelManagerReference: PocketTTSModelManager?
        weak var ttsManagerReference: TTSManager?
        let keyVoxSpeakIntroController = KeyVoxSpeakIntroController(
            defaults: settingsDefaults,
            forcePresentation: runtimeFlags.forceKeyVoxSpeakIntro,
            forceFasterPresentation: runtimeFlags.forceKeyVoxSpeakFasterIntro,
            forceReinviteNeverUsedPresentation: runtimeFlags.forceKeyVoxSpeakReinviteNeverUsed,
            forceReinviteUsedBeforePresentation: runtimeFlags.forceKeyVoxSpeakReinviteUsedBefore,
            isSharedModelInstalled: {
                pocketTTSModelManagerReference?.isSharedModelReady() ?? false
            },
            firstLaunchAt: { appFirstLaunchStore.firstLaunchAt },
            isSpeakWaitingForCheckmark: {
                ttsManagerReference?.isWaitingForBackgroundSafeCheckmark ?? false
            }
        )
        let speakClipboardReader = SpeakClipboardReader(
            pasteboard: UIPasteboard.general,
            defaults: settingsDefaults,
            onPastePromptShown: { [weak keyVoxSpeakIntroController] in
                keyVoxSpeakIntroController?.markPasteSetupDue()
            }
        )
        let settingsStore = AppSettingsStore(defaults: settingsDefaults)
        let keyVoxVibesSheetController = KeyVoxVibesSheetController(defaults: settingsDefaults)
        weak var localRewriteModelManagerReference: LocalRewriteModelManager?
        let keyVoxVibesIntroController = KeyVoxVibesIntroController(
            defaults: settingsDefaults,
            forcePresentation: runtimeFlags.forceKeyVoxVibesIntro,
            forceUpdatePresentation: runtimeFlags.forceKeyVoxVibesUpdate,
            forcePurchasedUpdatePresentation: runtimeFlags.forceKeyVoxVibesUpdatePurchased,
            isVibesAIInstalled: {
                localRewriteModelManagerReference?.isModelReady() ?? false
            },
            isSavedStateReadable: { onboardingStore.hasResolvedPersistentState }
        )
        let linguisticAnalyzer = DictationLinguisticAnalyzer.make(
            portableResourceDirectory: { Bundle.main.resourceURL }
        )
        let whisperService = WhisperService(
            modelPathResolver: modelLocator.resolvedWhisperModelPath,
            linguisticAnalyzer: linguisticAnalyzer
        )
        whisperService.updateLanguage(settingsStore.whisperDictationLanguage)
        let parakeetService = ParakeetService(modelURLResolver: modelLocator.resolvedParakeetModelDirectoryURL)
        let activeProviderRouter = SwitchableDictationProvider(initialProvider: whisperService)
        let modelManager = ModelManager(
            fileManager: fileManager,
            modelLocator: modelLocator,
            backgroundJobStore: backgroundDownloadJobStore,
            lifecycleProvider: { modelID in
                switch modelID {
                case .whisperBase:
                    return whisperService
                case .parakeetTdtV3:
                    return parakeetService
                }
            },
            backgroundDownloadCoordinator: backgroundDownloadCoordinator
        )
        let postProcessor = TranscriptionPostProcessor(linguisticAnalyzer: linguisticAnalyzer)
        let keyboardBridge = KeyVoxKeyboardBridge()
        let styleRewriteArtifactStore = StyleRewriteLatestArtifactStore(defaults: settingsDefaults)
        let localRewriteBackgroundDownloadJobStore = LocalRewriteBackgroundDownloadJobStore(
            fileManager: fileManager,
            jobURLProvider: { SharedPaths.localRewriteDownloadJobURL(fileManager: fileManager) }
        )
        let localRewriteBackgroundDownloadCoordinator = LocalRewriteBackgroundDownloadCoordinator(
            fileManager: fileManager,
            jobStore: localRewriteBackgroundDownloadJobStore,
            stagingArtifactURLProvider: {
                guard let stagingRootURL = SharedPaths.localRewriteModelStagingDirectoryURL(
                    fileManager: fileManager
                ) else {
                    throw LocalRewriteModelInstallError.appGroupUnavailable
                }
                return stagingRootURL.appendingPathComponent(
                    LocalRewriteModelCatalog.descriptor.artifact.filename,
                    isDirectory: false
                )
            }
        )
        let localRewriteModelManager = LocalRewriteModelManager(
            fileManager: fileManager,
            backgroundDownloadCoordinator: localRewriteBackgroundDownloadCoordinator
        )
        localRewriteModelManagerReference = localRewriteModelManager
        keyVoxVibesIntroController.settleUpdateAudience()
        let localRewriteInferenceService = LocalRewriteInferenceService(
            modelURLProvider: { [weak localRewriteModelManager] in
                localRewriteModelManager?.installedModelURL()
            },
            adapterURLProvider: { [weak localRewriteModelManager] adapter in
                switch adapter {
                case .polished:
                    return localRewriteModelManager?.polishedLoRAURL()
                case .casual:
                    return localRewriteModelManager?.casualLoRAURL()
                }
            }
        )
        let localStyleRewriteTextTransformer = LocalStyleRewriteTextTransformer(
            inferenceService: localRewriteInferenceService,
            linguisticAnalyzer: linguisticAnalyzer
        )
        let styleRewritePipelineCoordinator = StyleRewritePipelineCoordinator(
            selectedStyleProvider: {
                guard localRewriteModelManager.isModelReady() else { return .none }
                return AppSettingsStore.resolvedSelectedVibe(from: settingsDefaults)
            },
            artifactStore: styleRewriteArtifactStore,
            textTransformer: localStyleRewriteTextTransformer,
            dictionaryEntries: { dictionaryStore.entries.map(\.phrase) },
            releaseResources: { reason in
                await localStyleRewriteTextTransformer.releaseResources(reason: reason)
            }
        )
        var ttsManagerRef: TTSManager?
        let recorder = AudioRecorder(
            preferBuiltInMicrophoneProvider: { [weak settingsStore] in
                settingsStore?.preferBuiltInMicrophone ?? true
            }
        )
        
        recorder.heartbeatCallback = { [weak keyboardBridge, weak recorder] in
            let hasBluetoothAudioRoute = recorder?.audioSession.currentRoute.inputs.contains(where: {
                $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE
            }) == true || recorder?.audioSession.currentRoute.outputs.contains(where: {
                $0.portType == .bluetoothA2DP || $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE
            }) == true
            keyboardBridge?.touchHeartbeat(sessionHasBluetoothAudioRoute: hasBluetoothAudioRoute)
        }
        recorder.liveMeterUpdateHandler = { [weak keyboardBridge] level, signalState in
            keyboardBridge?.publishLiveMeter(level: level, signalState: signalState)
        }

        let transcriptionManager = TranscriptionManager(
            recorder: recorder,
            transcriptionService: activeProviderRouter,
            dictionaryStore: dictionaryStore,
            weeklyWordStatsStore: weeklyWordStatsStore,
            postProcessor: postProcessor,
            keyboardBridge: keyboardBridge,
            interruptedCaptureRecoveryStore: interruptedCaptureRecoveryStore,
            modelPathProvider: modelLocator.resolvedWhisperModelPath,
            modelAvailabilityProvider: { [weak activeProviderRouter] in
                activeProviderRouter?.isModelReady ?? false
            },
            missingModelMessageProvider: { [weak settingsStore] in
                settingsStore?.activeDictationProvider.missingModelMessage ?? String(localized: "Required dictation model not found.", comment: "Dictation error message when the selected dictation model is missing.")
            },
            autoParagraphsEnabledProvider: { [weak settingsStore] in
                settingsStore?.autoParagraphsEnabled ?? true
            },
            listFormattingEnabledProvider: { [weak settingsStore] in
                settingsStore?.listFormattingEnabled ?? true
            },
            capsLockEnabledProvider: {
                settingsDefaults.object(forKey: UserDefaultsKeys.capsLockEnabled) as? Bool ?? false
            },
            processOutputTextWithContext: { [weak styleRewritePipelineCoordinator] context in
                await styleRewritePipelineCoordinator?.processOutputText(context) ?? .unchanged(context.baseText)
            },
            outputProcessingRequiresDeterministicVariantsProvider: { [weak styleRewritePipelineCoordinator] in
                styleRewritePipelineCoordinator?.requiresDeterministicVariantsForOutputProcessing ?? false
            },
            recordPipelineResult: { [weak styleRewritePipelineCoordinator] result, selectedText in
                styleRewritePipelineCoordinator?.recordLatestArtifact(
                    from: result,
                    selectedText: selectedText
                )
            },
            recordSuccessfulDictation: { [weak appReviewRequestStore] in
                appReviewRequestStore?.recordSuccessfulDictation()
            },
            prewarmStyleRewriteForUpcomingDictation: { [weak styleRewritePipelineCoordinator] in
                Task { @MainActor [weak styleRewritePipelineCoordinator] in
                    styleRewritePipelineCoordinator?.prewarmForUpcomingDictationIfNeeded()
                }
            },
            releaseStyleRewritePrewarmSession: { [weak styleRewritePipelineCoordinator] reason in
                await styleRewritePipelineCoordinator?.releasePrewarmSession(reason: reason)
            },
            sessionDisableTimingProvider: { [weak settingsStore] in
                settingsStore?.sessionDisableTiming ?? .default
            },
            isTTSPlaybackActiveProvider: {
                ttsManagerRef?.isActive ?? false
            },
            sessionDisableTimingPublisher: settingsStore.$sessionDisableTiming.eraseToAnyPublisher(),
            sessionPolicy: .default
        )
        let ttsPreviewPlayer = TTSPreviewPlayer(
            appHaptics: appHaptics,
            isRecordingSessionActiveProvider: { [weak transcriptionManager] in
                transcriptionManager?.isSessionActive ?? false
            },
            preferBuiltInMicrophoneProvider: { [weak settingsStore] in
                settingsStore?.preferBuiltInMicrophone ?? true
            }
        )
        let ttsPlaybackCoordinator = TTSPlaybackCoordinator(
            preferBuiltInMicrophoneProvider: { [weak settingsStore] in
                settingsStore?.preferBuiltInMicrophone ?? true
            }
        )
        let ttsSystemPlaybackController = TTSSystemPlaybackController()
        let ttsEngine = PocketTTSEngine(
            fileManager: fileManager,
            linguisticAnalyzer: linguisticAnalyzer,
            runtimeFactory: { assetLayout in
                FallbackPocketTTSEngineRuntime(
                    primary: SpeakAUPocketTTSRuntime(assetLayout: assetLayout),
                    makeFallback: {
                        InProcessPocketTTSEngineRuntime(
                            assetLayout: assetLayout,
                            linguisticAnalyzer: linguisticAnalyzer
                        )
                    }
                )
            }
        )
        let pocketTTSBackgroundDownloadJobStore = PocketTTSBackgroundDownloadJobStore(
            fileManager: fileManager,
            jobURLProvider: { SharedPaths.pocketTTSDownloadJobURL(fileManager: fileManager) }
        )
        let pocketTTSBackgroundDownloadCoordinator = PocketTTSBackgroundDownloadCoordinator(
            fileManager: fileManager,
            jobStore: pocketTTSBackgroundDownloadJobStore,
            stagingRootProvider: { target in
                try PocketTTSModelManager.makeStagingRootURL(fileManager: fileManager, target: target)
            }
        )
        ResumableDownloadLeftovers.removeAll(
            exceptPartialFilesOf: [
                backgroundDownloadCoordinator.transport,
                localRewriteBackgroundDownloadCoordinator.transport,
                pocketTTSBackgroundDownloadCoordinator.transport,
            ].map(\.resumeDataStore),
            fileManager: fileManager
        )
        let pocketTTSModelManager = PocketTTSModelManager(
            fileManager: fileManager,
            backgroundDownloadCoordinator: pocketTTSBackgroundDownloadCoordinator
        )
        pocketTTSModelManagerReference = pocketTTSModelManager
        keyVoxSpeakIntroController.settleOneTimeSheetAudiences()
        let ttsManager = TTSManager(
            settingsStore: settingsStore,
            appHaptics: appHaptics,
            keyboardBridge: keyboardBridge,
            engine: ttsEngine,
            playbackCoordinator: ttsPlaybackCoordinator,
            purchaseGate: ttsPurchaseController,
            systemPlaybackController: ttsSystemPlaybackController,
            forceRegenerationForMatchingTranscript: runtimeFlags.forceTTSRegeneration,
            clipboardTextProvider: { [speakClipboardReader] in
                speakClipboardReader.readText()
            },
            effectiveVoiceProvider: { [weak settingsStore, weak pocketTTSModelManager] in
                guard let settingsStore else { return .alba }
                guard let pocketTTSModelManager else { return settingsStore.ttsVoice }
                return Self.resolvedTTSVoiceSelection(
                    selectedVoice: settingsStore.ttsVoice,
                    pocketTTSModelManager: pocketTTSModelManager
                )
            },
            onNewGenerationPlaybackStarted: { [weak keyVoxSpeakIntroController] in
                keyVoxSpeakIntroController?.markFeatureUsed()
            }
        )
        ttsManagerReference = ttsManager
        pocketTTSModelManager.onDidInvalidateInstalledAssets = { [weak ttsManager] in
            Task { @MainActor [weak ttsManager] in
                ttsManager?.unloadRuntimeImmediately(reason: .assetInvalidated)
            }
        }
        localRewriteModelManager.onDidInvalidateInstalledModel = { [weak localRewriteInferenceService] in
            Task { @MainActor [weak localRewriteInferenceService] in
                await localRewriteInferenceService?.unload()
            }
        }
        let speakAnywhereSetupPresence = SpeakAnywhereSetupPresence()
        let audioModeCoordinator = AudioModeCoordinator(
            transcriptionManager: transcriptionManager,
            ttsManager: ttsManager,
            appTabRouter: appTabRouter,
            ttsPurchaseGate: ttsPurchaseController,
            isSpeakAnywhereSetupShowing: { speakAnywhereSetupPresence.isShowing }
        )
        ttsManagerRef = ttsManager
        let pageLookStore = PageLookStore(defaults: settingsDefaults)
        let iCloudSyncCoordinator = CloudSyncCoordinator(
            settingsStore: settingsStore,
            pageLookStore: pageLookStore,
            dictionaryStore: dictionaryStore,
            defaults: settingsDefaults,
            hasExistingLocalInstallation: !onboardingStore.hasResolvedPersistentState
                || onboardingStore.hasCompletedOnboarding,
            forceFreshDictionaryInstall: runtimeFlags.forceFreshDictionaryInstall
        )
        let scratchClipsOnboardingPreview = runtimeFlags.forceScratchClipsOnboarding
            ? ScratchClipsOnboardingPreview()
            : nil
        if let scratchClipsOnboardingPreview {
            scratchClipsOnboardingPreview.removeClipsFromToolbar(in: settingsStore)
            scratchClipsOnboardingPreview.holdKeyboardOrder(in: settingsDefaults)
        } else {
            ScratchClipsOnboardingPreview.returnKeyboardOrder(in: settingsDefaults)
        }
        let weeklyWordStatsCloudSync = WeeklyWordStatsCloudSync(
            weeklyWordStatsStore: weeklyWordStatsStore
        )
        let sessionLiveActivityCoordinator = KeyVoxSessionLiveActivityCoordinator(
            initialIsSessionActive: transcriptionManager.isSessionActive,
            initialSessionDisablePending: transcriptionManager.sessionDisablePending,
            initialLiveActivitiesEnabled: settingsStore.liveActivitiesEnabled,
            initialWeeklyWordCount: weeklyWordStatsStore.combinedWordCount,
            isSessionActivePublisher: transcriptionManager.$isSessionActive.eraseToAnyPublisher(),
            sessionDisablePendingPublisher: transcriptionManager.$sessionDisablePending.eraseToAnyPublisher(),
            liveActivitiesEnabledPublisher: settingsStore.$liveActivitiesEnabled.eraseToAnyPublisher(),
            weeklyWordCountPublisher: weeklyWordStatsStore.$snapshot
                .map(\.combinedWordCount)
                .eraseToAnyPublisher()
        )
        let shortcutDictationCoordinator = ShortcutDictationCoordinator(
            sessionController: transcriptionManager,
            liveActivityCoordinator: sessionLiveActivityCoordinator
        )
        let shortcutSpeakCoordinator = ShortcutSpeakCoordinator(
            canStartNewSpeak: { ttsPurchaseController.canStartNewTTSSpeak },
            isStartingCommand: { audioModeCoordinator.isTransitioning },
            voiceID: { ttsManager.effectiveVoiceProvider().rawValue },
            startSpeaking: { request in
                KeyVoxIPCBridge.writeTTSRequest(request)
                audioModeCoordinator.handleStartTTSFromPendingRequest(origin: .speakAnywhereAction)
            },
            handOffToApp: { request in
                if let request {
                    KeyVoxIPCBridge.writeTTSRequest(request)
                }
                KeyVoxIPCBridge.writePendingURLRoute(KeyVoxSpeakShortcutIntent.launchURL.absoluteString)
            },
            playback: {
                ShortcutSpeakPlayback(
                    activeRequestID: ttsManager.activeRequest?.id,
                    activeRequestText: ttsManager.activeRequest?.trimmedText,
                    activeRequestVoiceID: ttsManager.activeRequest?.voiceID,
                    state: ttsManager.state,
                    errorMessage: ttsManager.lastErrorMessage
                )
            }
        )
        let appUpdateCoordinator = AppUpdateCoordinator(defaults: settingsDefaults)
        let hingePresence = AppHingePresence()
        let promotionCenter = PromotionCenter(
            platform: .iOS,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
            defaults: settingsDefaults,
            usesBundledManifest: runtimeFlags.useLocalPromotionManifest,
            previewCampaignID: runtimeFlags.promotionPreviewCampaignID,
            screens: IOSPromotionScreen.names,
            facts: IOSPromotionFact.facts(from: settingsStore, hingePresence: hingePresence),
            usedCampaignOptions: PromotionUsedCampaignOptions(
                showsUsedCampaigns: runtimeFlags.showUsedPromotions,
                resetValue: runtimeFlags.resetUsedPromotions
            )
        )
        keyboardBridge.isWarmStartAvailable = { [weak transcriptionManager, weak settingsStore, weak ttsManager] in
            KeyboardWarmStartPolicy.isWarmStartAvailable(
                isAppActive: UIApplication.shared.applicationState == .active,
                isDictationSessionActive: transcriptionManager?.isSessionActive ?? false,
                isDictationInProgress: transcriptionManager.map { $0.state != .idle } ?? false,
                isTTSActive: ttsManager?.isActive ?? false,
                liveActivitiesEnabled: settingsStore?.liveActivitiesEnabled ?? true
            )
        }
        keyboardBridge.onStartRecordingCommand = {
            audioModeCoordinator.handleStartRecordingCommand()
        }
        keyboardBridge.onStopRecordingCommand = {
            transcriptionManager.handleStopRecordingCommand()
        }
        keyboardBridge.onCancelRecordingCommand = {
            transcriptionManager.cancelCurrentUtterance()
        }
        keyboardBridge.onDisableSessionCommand = {
            transcriptionManager.handleDisableSessionCommand()
        }
        keyboardBridge.onStyleRewriteRequestCommand = {
            Task { @MainActor in
                await styleRewritePipelineCoordinator.handleKeyboardStyleRewriteRequest()
            }
        }
        keyboardBridge.onStartTTSCommand = {
            audioModeCoordinator.handleStartTTSFromPendingRequest()
        }
        keyboardBridge.onStopTTSCommand = {
            audioModeCoordinator.handleStopTTS()
        }
        keyboardBridge.onPauseTTSCommand = {
            audioModeCoordinator.handlePauseTTS()
        }
        keyboardBridge.onResumeTTSCommand = {
            audioModeCoordinator.handleResumeTTS()
        }
        recorder.audioInterruptedCaptureHandler = { [weak transcriptionManager] interruptedCapture in
            Task { @MainActor [weak transcriptionManager] in
                await transcriptionManager?.deliverRecorderInterruptedCapture(interruptedCapture)
            }
        }
        recorder.audioSessionInterruptedHandler = { [weak transcriptionManager] in
            Task { @MainActor [weak transcriptionManager] in
                await transcriptionManager?.handleRecorderSessionInterrupted()
            }
        }
        keyboardBridge.registerObservers()

        self.dictionaryStore = dictionaryStore
        self.settingsStore = settingsStore
        self.pageLookStore = pageLookStore
        let appDatabase = scratchClipsOnboardingPreview?.makeDatabase() ?? AppDatabase()
        let scratchStore = ScratchStore(database: appDatabase)
        let clipStore = ClipStore(database: appDatabase, scratchStore: scratchStore)
        self.scratchStore = scratchStore
        self.clipStore = clipStore
        self.clipsKeyboardHandoff = ClipsKeyboardHandoff(clipStore: clipStore, scratchStore: scratchStore)
        self.onboardingStore = onboardingStore
        self.dictationShortcutSetupIntroController = dictationShortcutSetupIntroController
        self.weeklyWordStatsStore = weeklyWordStatsStore
        self.appReviewRequestStore = appReviewRequestStore
        self.appReviewRequestCoordinator = appReviewRequestCoordinator
        self.appTabRouter = appTabRouter
        self.appHaptics = appHaptics
        self.ttsPurchaseController = ttsPurchaseController
        self.keyVoxSpeakIntroController = keyVoxSpeakIntroController
        self.speakClipboardReader = speakClipboardReader
        self.keyVoxVibesSheetController = keyVoxVibesSheetController
        self.keyVoxVibesIntroController = keyVoxVibesIntroController
        let scratchClipsGuidanceStore = ScratchClipsGuidanceStore(
            defaults: scratchClipsOnboardingPreview?.makeGuidanceDefaults() ?? settingsDefaults
        )
        self.scratchClipsGuidanceStore = scratchClipsGuidanceStore
        self.scratchClipsIntroController = ScratchClipsIntroController(
            guidanceStore: scratchClipsGuidanceStore,
            appTabRouter: appTabRouter
        )
        self.ttsPreviewPlayer = ttsPreviewPlayer
        self.whisperService = whisperService
        self.parakeetService = parakeetService
        self.activeProviderRouter = activeProviderRouter
        self.ttsManager = ttsManager
        self.pocketTTSModelManager = pocketTTSModelManager
        self.localRewriteModelManager = localRewriteModelManager
        self.styleRewritePipelineCoordinator = styleRewritePipelineCoordinator
        self.audioModeCoordinator = audioModeCoordinator
        self.modelManager = modelManager
        self.postProcessor = postProcessor
        self.keyboardBridge = keyboardBridge
        self.transcriptionManager = transcriptionManager
        self.iCloudSyncCoordinator = iCloudSyncCoordinator
        self.weeklyWordStatsCloudSync = weeklyWordStatsCloudSync
        self.sessionLiveActivityCoordinator = sessionLiveActivityCoordinator
        self.shortcutDictationCoordinator = shortcutDictationCoordinator
        self.shortcutSpeakCoordinator = shortcutSpeakCoordinator
        self.speakAnywhereSetupPresence = speakAnywhereSetupPresence
        self.appUpdateCoordinator = appUpdateCoordinator
        self.hingePresence = hingePresence
        self.promotionCenter = promotionCenter
        self.urlRouter = KeyVoxURLRouter(
            transcriptionManager: transcriptionManager,
            audioModeCoordinator: audioModeCoordinator,
            appTabRouter: appTabRouter,
            vibesSheetController: keyVoxVibesSheetController,
            keyVoxSpeakIntroController: keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: {
                pocketTTSModelManager.hasInstalledSpeakAssets(preferredVoice: settingsStore.ttsVoice)
            }
        )

        settingsStore.$activeDictationProvider
            .removeDuplicates()
            .sink { [weak self] provider in
                self?.applyActiveProviderSelection(provider)
            }
            .store(in: &cancellables)

        settingsStore.$whisperDictationLanguage
            .removeDuplicates()
            .sink { [weak self] language in
                self?.whisperService.updateLanguage(language)
            }
            .store(in: &cancellables)

        IOSPromotionFact.factsPublisher(from: settingsStore, hingePresence: hingePresence)
            .sink { [weak promotionCenter] facts in
                promotionCenter?.updateFacts(facts)
            }
            .store(in: &cancellables)

        modelManager.$modelStates
            .sink { [weak self] modelStates in
                self?.normalizeActiveProviderSelection(using: modelStates)
            }
            .store(in: &cancellables)

        pocketTTSModelManager.$voiceInstallStates
            .sink { [weak self] _ in
                self?.normalizeTTSVoiceSelection()
            }
            .store(in: &cancellables)

        pocketTTSModelManager.$sharedModelInstallState
            .sink { [weak self] _ in
                self?.normalizeTTSVoiceSelection()
            }
            .store(in: &cancellables)

        normalizeActiveProviderSelection(using: modelManager.modelStates)
        normalizeTTSVoiceSelection()
    }

    private func applyActiveProviderSelection(_ provider: AppSettingsStore.ActiveDictationProvider) {
        let activeProvider: any DictationProvider = switch provider {
        case .whisper:
            whisperService
        case .parakeet:
            parakeetService
        }

        // The model loads when a dictation starts and unloads when the session ends.
        activeProviderRouter.replaceActiveProvider(
            with: activeProvider,
            warmNewProviderIfReady: false
        )
    }

    private func normalizeActiveProviderSelection(
        using modelStates: [DictationModelID: ModelInstallState]
    ) {
        let selectedModelID = settingsStore.activeDictationProvider.modelID
        switch modelStates[selectedModelID] ?? .notInstalled {
        case .downloading, .installing, .ready:
            return
        case .notInstalled, .failed:
            break
        }

        let readyProviders = AppSettingsStore.ActiveDictationProvider.allCases.filter {
            if case .ready = modelStates[$0.modelID] ?? .notInstalled {
                return true
            }
            return false
        }

        if let fallback = readyProviders.first {
            settingsStore.activeDictationProvider = fallback
        } else if settingsStore.activeDictationProvider != .whisper {
            settingsStore.activeDictationProvider = .whisper
        }
    }

    private func normalizeTTSVoiceSelection() {
        let resolvedVoice = Self.resolvedTTSVoiceSelection(
            selectedVoice: settingsStore.ttsVoice,
            pocketTTSModelManager: pocketTTSModelManager
        )
        guard settingsStore.ttsVoice != resolvedVoice else { return }
        settingsStore.ttsVoice = resolvedVoice
    }

    private static func resolvedTTSVoiceSelection(
        selectedVoice: AppSettingsStore.TTSVoice,
        pocketTTSModelManager: PocketTTSModelManager
    ) -> AppSettingsStore.TTSVoice {
        if pocketTTSModelManager.isVoiceReady(selectedVoice) {
            return selectedVoice
        }

        return pocketTTSModelManager.installedVoices().first ?? selectedVoice
    }

}
