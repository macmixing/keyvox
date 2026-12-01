import Foundation

@MainActor
final class KeyVoxURLRouter {
    private let audioModeCoordinator: AudioModeCoordinator
    private let transcriptionManager: TranscriptionManager
    private let ttsManager: TTSManager
    private let appTabRouter: AppTabRouter
    private let vibesPurchaseController: KeyVoxVibesPurchaseController
    private let keyVoxSpeakIntroController: KeyVoxSpeakIntroController
    private let hasInstalledSpeakAssets: () -> Bool

    init(
        transcriptionManager: TranscriptionManager,
        ttsManager: TTSManager,
        audioModeCoordinator: AudioModeCoordinator,
        appTabRouter: AppTabRouter,
        vibesPurchaseController: KeyVoxVibesPurchaseController,
        keyVoxSpeakIntroController: KeyVoxSpeakIntroController,
        hasInstalledSpeakAssets: @escaping () -> Bool
    ) {
        self.audioModeCoordinator = audioModeCoordinator
        self.transcriptionManager = transcriptionManager
        self.ttsManager = ttsManager
        self.appTabRouter = appTabRouter
        self.vibesPurchaseController = vibesPurchaseController
        self.keyVoxSpeakIntroController = keyVoxSpeakIntroController
        self.hasInstalledSpeakAssets = hasInstalledSpeakAssets
    }

    func route(for url: URL) -> KeyVoxURLRoute? {
        KeyVoxURLRoute(url: url)
    }

    func handle(route: KeyVoxURLRoute, shouldPresentReturnToHost: Bool = true) {
        switch route {
        case .startRecording:
            audioModeCoordinator.handleStartRecordingCommand(isFromURL: shouldPresentReturnToHost)
        case .stopRecording:
            transcriptionManager.handleStopRecordingCommand()
        case .startTTS:
            SpeakBenchmarkRequestStager.stagePendingRequest()
            if let request = KeyVoxIPCBridge.readTTSRequest(),
               request.trimmedText.isEmpty == false {
                audioModeCoordinator.handleStartTTSFromPendingRequest(
                    showPreparationView: request.sourceSurface == .keyboard && shouldPresentReturnToHost
                )
            } else if SpeakBenchmarkRequestStager.isBenchmarkLaunch == false {
                ttsManager.dismissPlaybackPreparationView()
                audioModeCoordinator.handleSpeakClipboardFromApp()
            }
        case .openSpeakSetup:
            keyVoxSpeakIntroController.presentHelp(hasInstalledSpeakAssets: hasInstalledSpeakAssets())
        case .openDictionary:
            appTabRouter.selectTab(.dictionary, suppressesHaptic: true)
        case .openSettings:
            appTabRouter.selectTab(.settings, suppressesHaptic: true)
        case .openVibes:
            appTabRouter.selectTab(.style, suppressesHaptic: true)
            vibesPurchaseController.presentIntroSheet()
        case .openVibesTrialStart:
            appTabRouter.selectTab(.style, suppressesHaptic: true)
            vibesPurchaseController.presentIntroSheet(presentation: .trialStart)
        case .openVibesModelRecovery:
            appTabRouter.selectTab(.style, suppressesHaptic: true)
            vibesPurchaseController.presentKeyboardModelRecoverySheet()
        }
    }

    func handle(url: URL) {
        guard let route = route(for: url) else {
            #if DEBUG
            print("Ignoring unsupported KeyVox URL: \(url.absoluteString)")
            #endif
            return
        }

        handle(route: route)
    }
}
