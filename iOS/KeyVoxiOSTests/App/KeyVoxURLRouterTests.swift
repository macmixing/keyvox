import Foundation
import KeyVoxCore
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyVoxURLRouterTests {
    @Test func startRecordingRouteCanSkipReturnToHostPresentation() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        let router = KeyVoxURLRouter(
            transcriptionManager: harness.manager,
            audioModeCoordinator: harness.audioModeCoordinator,
            appTabRouter: harness.appTabRouter,
            vibesPurchaseController: harness.vibesPurchaseController,
            keyVoxSpeakIntroController: harness.keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: { false }
        )

        router.handle(route: .startRecording, shouldPresentReturnToHost: false)
        try await waitUntil { harness.manager.state == .recording }

        #expect(harness.manager.isReturnToHostViewPresented == false)
    }

    @Test func startRecordingRouteCanPresentReturnToHostWhenRequested() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        let router = KeyVoxURLRouter(
            transcriptionManager: harness.manager,
            audioModeCoordinator: harness.audioModeCoordinator,
            appTabRouter: harness.appTabRouter,
            vibesPurchaseController: harness.vibesPurchaseController,
            keyVoxSpeakIntroController: harness.keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: { false }
        )

        router.handle(route: .startRecording, shouldPresentReturnToHost: true)
        try await waitUntil { harness.manager.state == .recording }

        #expect(harness.manager.isReturnToHostViewPresented == true)
    }

    @Test func startTTSRoutePresentsUnlockWhenDailyLimitIsExhausted() async throws {
        let harness = try makeHarness(isTTSUnlocked: false, remainingFreeTTSSpeaksToday: 0)
        defer { harness.cleanup() }

        let router = KeyVoxURLRouter(
            transcriptionManager: harness.manager,
            audioModeCoordinator: harness.audioModeCoordinator,
            appTabRouter: harness.appTabRouter,
            vibesPurchaseController: harness.vibesPurchaseController,
            keyVoxSpeakIntroController: harness.keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: { false }
        )

        router.handle(route: .startTTS, shouldPresentReturnToHost: false)
        try await waitUntil { harness.purchaseGate.presentUnlockSheetCallCount > 0 }

        #expect(harness.purchaseGate.presentUnlockSheetCallCount == 1)
        #expect(harness.ttsManager.state == .idle)
    }

    @Test func aSpeakAnywhereRunLeavesTheTabAloneWhileASpeakAnywhereSetupShows() async throws {
        // Without text, where the app speaks the clipboard.
        #expect(try await tabAfterSpeakStart(isSpeakAnywhereSetupShowing: true) { _, router in
            router.handle(route: .startSpeakAnywhere, shouldPresentReturnToHost: false)
        } == .settings)

        // With text, where the action starts Speak itself.
        #expect(try await tabAfterSpeakStart(isSpeakAnywhereSetupShowing: true) { harness, _ in
            harness.audioModeCoordinator.handleStartTTSFromPendingRequest(origin: .speakAnywhereAction)
        } == .settings)
    }

    @Test func aSpeakAnywhereRunShowsHomeWhenNoSpeakAnywhereSetupShows() async throws {
        #expect(try await tabAfterSpeakStart(isSpeakAnywhereSetupShowing: false) { _, router in
            router.handle(route: .startSpeakAnywhere, shouldPresentReturnToHost: false)
        } == .home)

        #expect(try await tabAfterSpeakStart(isSpeakAnywhereSetupShowing: false) { harness, _ in
            harness.audioModeCoordinator.handleStartTTSFromPendingRequest(origin: .speakAnywhereAction)
        } == .home)
    }

    @Test func otherSpeakStartsStillShowHomeWhileASpeakAnywhereSetupShows() async throws {
        #expect(try await tabAfterSpeakStart(isSpeakAnywhereSetupShowing: true) { _, router in
            router.handle(route: .startTTS, shouldPresentReturnToHost: false)
        } == .home)

        #expect(try await tabAfterSpeakStart(isSpeakAnywhereSetupShowing: true) { harness, _ in
            harness.audioModeCoordinator.handleStartTTSFromPendingRequest()
        } == .home)

        #expect(try await tabAfterSpeakStart(isSpeakAnywhereSetupShowing: true) { harness, _ in
            harness.audioModeCoordinator.handleSpeakClipboardFromApp()
        } == .home)
    }

    /// Starts Speak from the Settings tab and returns the tab the app is on afterwards.
    private func tabAfterSpeakStart(
        isSpeakAnywhereSetupShowing: Bool,
        start: (Harness, KeyVoxURLRouter) -> Void
    ) async throws -> ContainingAppTab {
        let harness = try makeHarness(
            isTTSUnlocked: true,
            isSpeakAnywhereSetupShowing: { isSpeakAnywhereSetupShowing }
        )
        defer { harness.cleanup() }
        harness.appTabRouter.selectedTab = .settings

        start(harness, makeRouter(harness))
        // Speak chooses the tab right after it checks that it may start.
        try await waitUntil { harness.purchaseGate.startCheckCount > 0 }

        return harness.appTabRouter.selectedTab
    }

    private func makeRouter(_ harness: Harness) -> KeyVoxURLRouter {
        KeyVoxURLRouter(
            transcriptionManager: harness.manager,
            audioModeCoordinator: harness.audioModeCoordinator,
            appTabRouter: harness.appTabRouter,
            vibesPurchaseController: harness.vibesPurchaseController,
            keyVoxSpeakIntroController: harness.keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: { false }
        )
    }

    @Test func openDictionaryRouteSelectsDictionaryTab() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        let router = KeyVoxURLRouter(
            transcriptionManager: harness.manager,
            audioModeCoordinator: harness.audioModeCoordinator,
            appTabRouter: harness.appTabRouter,
            vibesPurchaseController: harness.vibesPurchaseController,
            keyVoxSpeakIntroController: harness.keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: { false }
        )

        router.handle(route: .openDictionary, shouldPresentReturnToHost: false)

        #expect(harness.appTabRouter.selectedTab == .dictionary)
    }

    @Test func openSettingsRouteSelectsSettingsTab() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        let router = KeyVoxURLRouter(
            transcriptionManager: harness.manager,
            audioModeCoordinator: harness.audioModeCoordinator,
            appTabRouter: harness.appTabRouter,
            vibesPurchaseController: harness.vibesPurchaseController,
            keyVoxSpeakIntroController: harness.keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: { false }
        )

        router.handle(route: .openSettings, shouldPresentReturnToHost: false)

        #expect(harness.appTabRouter.selectedTab == .settings)
    }

    @Test func openVibesRouteSelectsStyleTabAndPresentsSheet() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        let router = KeyVoxURLRouter(
            transcriptionManager: harness.manager,
            audioModeCoordinator: harness.audioModeCoordinator,
            appTabRouter: harness.appTabRouter,
            vibesPurchaseController: harness.vibesPurchaseController,
            keyVoxSpeakIntroController: harness.keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: { false }
        )

        router.handle(route: .openVibes, shouldPresentReturnToHost: false)

        #expect(harness.appTabRouter.selectedTab == .style)
        #expect(harness.vibesPurchaseController.sheetPresentation != nil)
    }

    @Test func openSpeakSetupRoutePresentsSpeakSheetWithSetupScene() async throws {
        let harness = try makeHarness()
        defer { harness.cleanup() }

        let router = KeyVoxURLRouter(
            transcriptionManager: harness.manager,
            audioModeCoordinator: harness.audioModeCoordinator,
            appTabRouter: harness.appTabRouter,
            vibesPurchaseController: harness.vibesPurchaseController,
            keyVoxSpeakIntroController: harness.keyVoxSpeakIntroController,
            hasInstalledSpeakAssets: { false }
        )

        router.handle(route: .openSpeakSetup, shouldPresentReturnToHost: false)

        #expect(harness.keyVoxSpeakIntroController.isPresented)
        #expect(harness.keyVoxSpeakIntroController.introPresentation.displayedScenes.contains(.c))
    }

    private func makeHarness(
        isTTSUnlocked: Bool = false,
        remainingFreeTTSSpeaksToday: Int = TTSPurchaseController.dailyFreeSpeakLimit,
        isSpeakAnywhereSetupShowing: @escaping @MainActor () -> Bool = { false }
    ) throws -> Harness {
        let tempRootURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("KeyVoxURLRouterTests.\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRootURL, withIntermediateDirectories: true)

        let defaultsSuiteName = "KeyVoxURLRouterTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsSuiteName)!
        defaults.removePersistentDomain(forName: defaultsSuiteName)

        let modelURL = tempRootURL.appendingPathComponent("stub-model.bin")
        try Data("stub-model".utf8).write(to: modelURL)

        let recorder = StubAudioRecorder()
        let transcriptionService = StubDictationService()
        let dictionaryStore = DictionaryStore(
            fileManager: .default,
            baseDirectoryURL: tempRootURL.appendingPathComponent("Dictionary", isDirectory: true)
        )
        let weeklyWordStatsStore = WeeklyWordStatsStore(
            defaults: defaults,
            now: { Date(timeIntervalSince1970: 0) },
            installationIDGenerator: { "test-device" }
        )
        let settingsStore = AppSettingsStore(defaults: defaults)
        let manager = TranscriptionManager(
            recorder: recorder,
            transcriptionService: transcriptionService,
            dictionaryStore: dictionaryStore,
            weeklyWordStatsStore: weeklyWordStatsStore,
            postProcessor: TranscriptionPostProcessor(),
            keyboardBridge: KeyVoxKeyboardBridge(),
            interruptedCaptureRecoveryStore: InterruptedCaptureRecoveryStore(
                fileManager: .default,
                recoveryURLProvider: {
                    tempRootURL.appendingPathComponent("interrupted-capture.plist")
                }
            ),
            modelPathProvider: { modelURL.path }
        )
        let purchaseGate = StubTTSPurchaseGate(
            isTTSUnlocked: isTTSUnlocked,
            remainingFreeTTSSpeaksToday: remainingFreeTTSSpeaksToday
        )
        let ttsManager = TTSManager(
            settingsStore: settingsStore,
            appHaptics: AppHaptics(),
            keyboardBridge: KeyVoxKeyboardBridge(),
            engine: StubTTSEngine(),
            playbackCoordinator: TTSPlaybackCoordinator(),
            purchaseGate: purchaseGate,
            clipboardTextProvider: { "Test clipboard speech" }
        )
        let appTabRouter = AppTabRouter()
        let vibesPurchaseController = KeyVoxVibesPurchaseController(
            defaults: defaults,
            store: StubStoreUnlockStore(isUnlocked: false),
            now: { Date(timeIntervalSince1970: 0) },
            setSelectedVibe: { settingsStore.selectedVibe = $0 }
        )
        let audioModeCoordinator = AudioModeCoordinator(
            transcriptionManager: manager,
            ttsManager: ttsManager,
            appTabRouter: appTabRouter,
            ttsPurchaseGate: purchaseGate,
            isSpeakAnywhereSetupShowing: isSpeakAnywhereSetupShowing
        )
        let keyVoxSpeakIntroController = KeyVoxSpeakIntroController(defaults: defaults)

        return Harness(
            manager: manager,
            ttsManager: ttsManager,
            audioModeCoordinator: audioModeCoordinator,
            appTabRouter: appTabRouter,
            vibesPurchaseController: vibesPurchaseController,
            keyVoxSpeakIntroController: keyVoxSpeakIntroController,
            purchaseGate: purchaseGate,
            tempRootURL: tempRootURL,
            defaultsSuiteName: defaultsSuiteName
        )
    }
}

@MainActor
private final class Harness {
    let manager: TranscriptionManager
    let ttsManager: TTSManager
    let audioModeCoordinator: AudioModeCoordinator
    let appTabRouter: AppTabRouter
    let vibesPurchaseController: KeyVoxVibesPurchaseController
    let keyVoxSpeakIntroController: KeyVoxSpeakIntroController
    let purchaseGate: StubTTSPurchaseGate
    private let tempRootURL: URL
    private let defaultsSuiteName: String

    init(
        manager: TranscriptionManager,
        ttsManager: TTSManager,
        audioModeCoordinator: AudioModeCoordinator,
        appTabRouter: AppTabRouter,
        vibesPurchaseController: KeyVoxVibesPurchaseController,
        keyVoxSpeakIntroController: KeyVoxSpeakIntroController,
        purchaseGate: StubTTSPurchaseGate,
        tempRootURL: URL,
        defaultsSuiteName: String
    ) {
        self.manager = manager
        self.ttsManager = ttsManager
        self.audioModeCoordinator = audioModeCoordinator
        self.appTabRouter = appTabRouter
        self.vibesPurchaseController = vibesPurchaseController
        self.keyVoxSpeakIntroController = keyVoxSpeakIntroController
        self.purchaseGate = purchaseGate
        self.tempRootURL = tempRootURL
        self.defaultsSuiteName = defaultsSuiteName
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: tempRootURL)
        UserDefaults(suiteName: defaultsSuiteName)?.removePersistentDomain(forName: defaultsSuiteName)
    }
}

@MainActor
private final class StubAudioRecorder: AudioRecording {
    var isRecording = false
    var isMonitoring = false
    var currentCaptureDeviceName = "Test Microphone"
    var currentCaptureDuration: TimeInterval = 0
    var hasMeaningfulSpeechInCurrentCapture = false
    var timeSinceLastMeaningfulSpeech: TimeInterval?
    var lastCaptureWasAbsoluteSilence = false
    var lastCaptureHadActiveSignal = false
    var lastCaptureWasLikelySilence = false
    var lastCaptureWasLongTrueSilence = false
    var lastCaptureDuration: TimeInterval = 0
    var maxActiveSignalRunDuration: TimeInterval = 0

    func enableMonitoring() async throws {
        isMonitoring = true
    }

    func repairMonitoringAfterPlayback() async throws {
        isMonitoring = true
    }

    func startRecording() async throws {
        isMonitoring = true
        isRecording = true
    }

    func stopRecording() async -> StoppedCapture {
        isRecording = false
        return StoppedCaptureProcessor.process(
            snapshot: [],
            captureDuration: 0,
            maxActiveSignalRunDuration: 0,
            gapRemovalRMSThreshold: 0.0023,
            lowConfidenceRMSCutoff: 0.0032,
            trueSilenceWindowRMSThreshold: 0.0018,
            normalizationTargetPeak: 0.9,
            normalizationMaxGain: 3.0
        )
    }

    func ensureEngineRunning() async throws {
        isMonitoring = true
    }

    func stopMonitoring(keepAudioSessionActive: Bool) async throws {
        isMonitoring = false
    }

    func cancelCurrentUtterance() {
        isRecording = false
    }
}

@MainActor
private final class StubDictationService: DictationProvider {
    var lastResultWasLikelyNoSpeech = false
    var isModelReady = true

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        completion(nil)
    }

    func warmup() {}

    func unloadModel() {}

    func cancelTranscription() {}

    func updateDictionaryHintPrompt(_ prompt: String) {}
}

private struct StubTTSEngine: TTSEngine {
    var isPreparedForSynthesis: Bool { false }
    var synthesisKeepsSpeedInBackground: Bool { false }

    func prepareIfNeeded() async throws {}

    func prewarmVoiceIfNeeded(voiceID: String) async throws {}
    func prewarmOutsideApp(voiceID: String) async throws -> Bool { false }

    func unloadIfNeeded() {}

    func requestForegroundSynthesisImmediately() {}

    func requestBackgroundContinuationImmediately() {}

    func prepareForForegroundSynthesis() async {}

    func prepareForBackgroundContinuation() async {}

    func makeAudioStream(
        for text: String,
        voiceID: String,
        onBackgroundSpeedLost: @escaping @MainActor () -> KeyVoxTTSComputeMode
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        AsyncThrowingStream { continuation in
            continuation.finish()
        }
    }
}

private final class StubStoreUnlockStore: StoreUnlockStore {
    var isUnlocked: Bool

    init(isUnlocked: Bool) {
        self.isUnlocked = isUnlocked
    }

    func loadUnlockProduct(productID: String) async throws -> StoreUnlockProduct? {
        StoreUnlockProduct(id: productID, displayName: "Unlock", displayPrice: "$4.99")
    }

    func isUnlocked(productID: String) async throws -> Bool {
        isUnlocked
    }

    func purchase(productID: String) async throws -> Bool {
        isUnlocked = true
        return true
    }

    func restore(productID: String) async throws -> Bool {
        isUnlocked
    }
}

@MainActor
private final class StubTTSPurchaseGate: TTSPurchaseGating {
    let isTTSUnlocked: Bool
    let remainingFreeTTSSpeaksToday: Int
    private(set) var presentUnlockSheetCallCount = 0
    private(set) var startCheckCount = 0

    init(isTTSUnlocked: Bool, remainingFreeTTSSpeaksToday: Int) {
        self.isTTSUnlocked = isTTSUnlocked
        self.remainingFreeTTSSpeaksToday = remainingFreeTTSSpeaksToday
    }

    var canStartNewTTSSpeak: Bool {
        startCheckCount += 1
        return isTTSUnlocked || remainingFreeTTSSpeaksToday > 0
    }

    func refreshUsageIfNeeded() {}

    func presentUnlockSheet() {
        presentUnlockSheetCallCount += 1
    }

    func dismissUnlockSheet() {}

    func consumeFreeTTSSpeakIfNeeded() {}
}
