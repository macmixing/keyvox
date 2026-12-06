import Combine
import SwiftUI
import UIKit
import KeyVoxCore
import KeyVoxPromotions

@main
struct KeyVoxApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var appLaunchRouteStore: AppLaunchRouteStore
    @StateObject private var audioModeCoordinator: AudioModeCoordinator
    @StateObject private var transcriptionManager: TranscriptionManager
    @StateObject private var ttsManager: TTSManager
    @StateObject private var ttsPurchaseController: TTSPurchaseController
    @StateObject private var keyVoxSpeakIntroController: KeyVoxSpeakIntroController
    @StateObject private var keyVoxVibesPurchaseController: KeyVoxVibesPurchaseController
    @StateObject private var keyVoxVibesIntroController: KeyVoxVibesIntroController
    @StateObject private var ttsPreviewPlayer: TTSPreviewPlayer
    @StateObject private var shortcutSpeakCoordinator: ShortcutSpeakCoordinator
    @StateObject private var speakAnywhereSetupPresence: SpeakAnywhereSetupPresence
    @StateObject private var pocketTTSModelManager: PocketTTSModelManager
    @StateObject private var localRewriteModelManager: LocalRewriteModelManager
    @StateObject private var modelManager: ModelManager
    @StateObject private var settingsStore: AppSettingsStore
    @StateObject private var speakReaderLookStore: SpeakReaderLookStore
    @StateObject private var onboardingStore: OnboardingStore
    @StateObject private var dictationShortcutSetupIntroController: DictationShortcutSetupIntroController
    @StateObject private var weeklyWordStatsStore: WeeklyWordStatsStore
    @StateObject private var appReviewRequestCoordinator: AppReviewRequestCoordinator
    @StateObject private var appTabRouter: AppTabRouter
    @StateObject private var appUpdateCoordinator: AppUpdateCoordinator
    @StateObject private var promotionCenter: PromotionCenter
    @StateObject private var hingePresence: AppHingePresence
    private let appHaptics: AppHaptics
    private let urlRouter: KeyVoxURLRouter
    private let dictionaryStore: DictionaryStore
    private let speakClipboardReader: SpeakClipboardReader

    init() {
        let services = AppServiceRegistry.shared
        _appLaunchRouteStore = StateObject(wrappedValue: AppLaunchRouteStore.shared)
        _audioModeCoordinator = StateObject(wrappedValue: services.audioModeCoordinator)
        _transcriptionManager = StateObject(wrappedValue: services.transcriptionManager)
        _ttsManager = StateObject(wrappedValue: services.ttsManager)
        _ttsPurchaseController = StateObject(wrappedValue: services.ttsPurchaseController)
        _keyVoxSpeakIntroController = StateObject(wrappedValue: services.keyVoxSpeakIntroController)
        _keyVoxVibesPurchaseController = StateObject(wrappedValue: services.keyVoxVibesPurchaseController)
        _keyVoxVibesIntroController = StateObject(wrappedValue: services.keyVoxVibesIntroController)
        _ttsPreviewPlayer = StateObject(wrappedValue: services.ttsPreviewPlayer)
        _shortcutSpeakCoordinator = StateObject(wrappedValue: services.shortcutSpeakCoordinator)
        _speakAnywhereSetupPresence = StateObject(wrappedValue: services.speakAnywhereSetupPresence)
        _pocketTTSModelManager = StateObject(wrappedValue: services.pocketTTSModelManager)
        _localRewriteModelManager = StateObject(wrappedValue: services.localRewriteModelManager)
        _modelManager = StateObject(wrappedValue: services.modelManager)
        _settingsStore = StateObject(wrappedValue: services.settingsStore)
        _speakReaderLookStore = StateObject(
            wrappedValue: ScreenshotCapture.reader ? ScreenshotCapture.makeReaderLook() : services.speakReaderLookStore
        )
        _onboardingStore = StateObject(wrappedValue: services.onboardingStore)
        _dictationShortcutSetupIntroController = StateObject(
            wrappedValue: services.dictationShortcutSetupIntroController
        )
        _weeklyWordStatsStore = StateObject(wrappedValue: services.weeklyWordStatsStore)
        _appReviewRequestCoordinator = StateObject(wrappedValue: services.appReviewRequestCoordinator)
        _appTabRouter = StateObject(wrappedValue: services.appTabRouter)
        _appUpdateCoordinator = StateObject(wrappedValue: services.appUpdateCoordinator)
        _promotionCenter = StateObject(wrappedValue: services.promotionCenter)
        _hingePresence = StateObject(wrappedValue: services.hingePresence)
        appHaptics = services.appHaptics
        urlRouter = services.urlRouter
        dictionaryStore = services.dictionaryStore
        speakClipboardReader = services.speakClipboardReader
        let segmentedControlAppearance = UISegmentedControl.appearance()
        segmentedControlAppearance.selectedSegmentTintColor = .systemIndigo
        segmentedControlAppearance.setTitleTextAttributes(
            [
                .foregroundColor: UIColor.white,
                .font: UIFont.systemFont(ofSize: 15, weight: .regular)
            ],
            for: .normal
        )
        segmentedControlAppearance.setTitleTextAttributes(
            [
                .foregroundColor: UIColor.black,
                .font: UIFont.systemFont(ofSize: 15, weight: .heavy)
            ],
            for: .selected
        )
        configureLegacyBarAppearanceIfNeeded()
        ModelDownloadBackgroundTasks.register()
    }

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .overlay {
                    if UserDefaults.standard.bool(forKey: "ScreenshotKeyboard") {
                        ScreenshotKeyboardStage()
                    }
                }
                .persistentSystemOverlays(.hidden)
                .statusBarHidden(UserDefaults.standard.bool(forKey: "ScreenshotNoStatusBar"))
                .environment(\.appHaptics, appHaptics)
                .environmentObject(appLaunchRouteStore)
                .environmentObject(audioModeCoordinator)
                .environmentObject(transcriptionManager)
                .environmentObject(ttsManager)
                .environmentObject(ttsPurchaseController)
                .environmentObject(keyVoxSpeakIntroController)
                .environmentObject(keyVoxVibesPurchaseController)
                .environmentObject(keyVoxVibesIntroController)
                .environmentObject(ttsPreviewPlayer)
                .environmentObject(shortcutSpeakCoordinator)
                .environmentObject(speakAnywhereSetupPresence)
                .environmentObject(pocketTTSModelManager)
                .environmentObject(localRewriteModelManager)
                .environmentObject(modelManager)
                .environmentObject(settingsStore)
                .environmentObject(speakReaderLookStore)
                .environmentObject(onboardingStore)
                .environmentObject(dictationShortcutSetupIntroController)
                .environmentObject(weeklyWordStatsStore)
                .environmentObject(appReviewRequestCoordinator)
                .environmentObject(appTabRouter)
                .environmentObject(appUpdateCoordinator)
                .environmentObject(promotionCenter)
                .environmentObject(hingePresence)
                .environmentObject(dictionaryStore)
                .onChange(of: scenePhase, initial: true) { _, newPhase in
                    onboardingStore.resolvePersistentStateIfPossible(
                        isProtectedDataAvailable: UIApplication.shared.isProtectedDataAvailable
                    )
                    Self.log("scenePhase=\(String(describing: newPhase))")
                    switch newPhase {
                    case .active:
                        let initialRoute = appLaunchRouteStore.consumePendingShortcutRoute()
                            ?? appLaunchRouteStore.consumeInitialURLRoute()
                        if let initialRoute {
                            handle(route: initialRoute, shouldPresentReturnToHost: true)
                        }
                        speakClipboardReader.handleAppDidBecomeActive()
                        transcriptionManager.handleAppDidBecomeActive()
                        transcriptionManager.adoptSharedLastTranscription()
                        weeklyWordStatsStore.adoptPersistedSnapshot()
                        ttsManager.handleAppDidBecomeActive()
                        pocketTTSModelManager.handleAppDidBecomeActive()
                        localRewriteModelManager.handleAppDidBecomeActive()
                        modelManager.handleAppDidBecomeActive()
                        appUpdateCoordinator.handleAppDidBecomeActive()
                        promotionCenter.refresh()
                        onboardingStore.armPendingKeyboardTourRouteIfNeeded(
                            isKeyboardEnabledInSystemSettings: OnboardingKeyboardAccessProbe.isKeyboardEnabledInSystemSettings()
                        )
                        keyVoxVibesPurchaseController.refreshTrialStateIfNeeded()
                        let isShowingReturnToHost = transcriptionManager.isReturnToHostViewPresented
                            || appLaunchRouteStore.initialURLRoute == .startRecording
                        if isShowingReturnToHost == false,
                           appUpdateCoordinator.activePrompt == nil,
                           dictationShortcutSetupIntroController.wantsPresentationOnEligibleLaunch
                            || dictationShortcutSetupIntroController.hasPresentedThisLaunch {
                            keyVoxSpeakIntroController.markDeferredUntilNextEligibleLaunch()
                            keyVoxSpeakIntroController.cancelPendingPresentation()
                            keyVoxVibesIntroController.markDeferredUntilNextEligibleLaunch()
                            keyVoxVibesIntroController.cancelPendingPresentation()
                            dictationShortcutSetupIntroController.schedulePresentationIfEligible(
                                onboardingStore: onboardingStore
                            )
                        } else if keyVoxVibesIntroController.wantsPresentationOnEligibleLaunch {
                            keyVoxSpeakIntroController.markDeferredUntilNextEligibleLaunch()
                            keyVoxVibesIntroController.handleAppDidBecomeActive(
                                onboardingStore: onboardingStore,
                                isShowingReturnToHost: isShowingReturnToHost
                            )
                        } else {
                            keyVoxSpeakIntroController.handleAppDidBecomeActive(
                                onboardingStore: onboardingStore,
                                isShowingReturnToHost: isShowingReturnToHost
                            )
                        }
                    case .background:
                        transcriptionManager.handleAppDidEnterBackground()
                        ttsManager.handleAppDidEnterBackground()
                        modelManager.handleAppDidEnterBackground()
                        onboardingStore.handleAppDidEnterBackground()
                        keyVoxSpeakIntroController.handleAppDidEnterBackground()
                        speakClipboardReader.handleAppDidEnterBackground()
                    case .inactive:
                        ttsManager.handleAppWillResignActive()
                        pocketTTSModelManager.handleAppWillResignActive()
                        localRewriteModelManager.handleAppWillResignActive()
                        modelManager.handleAppWillResignActive()
                    @unknown default:
                        break
                    }
                }
                .onReceive(NotificationCenter.default.publisher(
                    for: UIApplication.protectedDataDidBecomeAvailableNotification
                )) { _ in
                    onboardingStore.resolvePersistentStateIfPossible(
                        isProtectedDataAvailable: true
                    )
                }
                .onOpenURL { url in
                    if let route = KeyVoxURLRoute(url: url) {
                        Self.log(
                            "onOpenURL route=\(String(describing: route)) shouldPresentReturnToHost=\(String(scenePhase != .active)) scenePhase=\(String(describing: scenePhase))"
                        )
                        handle(
                            route: route,
                            shouldPresentReturnToHost: scenePhase != .active
                        )
                    } else {
                        urlRouter.handle(url: url)
                    }
                }
                .onChange(of: appLaunchRouteStore.routeEventSequence, initial: false) { _, _ in
                    guard scenePhase == .active,
                          let stagedRoute = appLaunchRouteStore.consumeInitialURLRoute() else {
                        return
                    }
                    handle(route: stagedRoute, shouldPresentReturnToHost: false)
                }
        }
    }

    private func handle(route: KeyVoxURLRoute, shouldPresentReturnToHost: Bool) {
        if onboardingStore.shouldShowOnboarding, route.isFeatureSheetRoute {
            Self.log("ignored onboarding route=\(String(describing: route))")
            return
        }

        Self.log(
            "handle route=\(String(describing: route)) shouldPresentReturnToHost=\(String(shouldPresentReturnToHost))"
        )
        if route == .startRecording, shouldPresentReturnToHost {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                transcriptionManager.isReturnToHostViewPresented = true
            }
            appLaunchRouteStore.clearInitialPresentationRoute()
        }

        urlRouter.handle(route: route, shouldPresentReturnToHost: shouldPresentReturnToHost)
    }

    private func configureLegacyBarAppearanceIfNeeded() {
        guard #unavailable(iOS 26.0) else { return }

        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithDefaultBackground()

        let navigationBarAppearance = UINavigationBarAppearance()
        navigationBarAppearance.configureWithDefaultBackground()

        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = tabBarAppearance
        tabBar.scrollEdgeAppearance = tabBarAppearance

        let navigationBar = UINavigationBar.appearance()
        navigationBar.standardAppearance = navigationBarAppearance
        navigationBar.scrollEdgeAppearance = navigationBarAppearance
        navigationBar.compactAppearance = navigationBarAppearance
    }

    private static func log(_ message: String) {
        #if DEBUG
        NSLog("[KeyVoxApp] %@", message)
        #endif
    }
}

private extension KeyVoxURLRoute {
    var isFeatureSheetRoute: Bool {
        switch self {
        case .openSpeakSetup, .openVibes, .openVibesTrialStart, .openVibesModelRecovery:
            return true
        case .startRecording, .stopRecording, .startTTS, .startSpeakAnywhere, .openDictionary, .openSettings:
            return false
        }
    }
}

// Throwaway: an empty compose screen that keeps an invisible field focused, holding the draft set
// for it, so the keyboard shows over it.
private struct ScreenshotKeyboardStage: View {
    @State private var text = UserDefaults.standard.string(forKey: "ScreenshotKeyboardText") ?? ""
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            (UserDefaults.standard.bool(forKey: "ScreenshotBlackStage") ? Color.black : Color(red: 0.106, green: 0.094, blue: 0.255)).ignoresSafeArea()
            if UserDefaults.standard.bool(forKey: "ScreenshotComposeHeader") {
                VStack(spacing: 28) {
                    Text(verbatim: "New Message")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                    HStack {
                        Text(verbatim: "To:")
                            .font(.system(size: 17))
                            .foregroundStyle(Color(white: 0.7))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 46)
                    .background(Color(red: 0.145, green: 0.137, blue: 0.29), in: Capsule())
                    .padding(.horizontal, 16)
                }
                .padding(.top, 24)
            }
            TextField("", text: $text)
                .focused($isFocused)
                .opacity(0.01)
        }
        .onAppear { isFocused = true }
    }
}
