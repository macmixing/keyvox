import Foundation
import SwiftUI
import UIKit

struct KeyVoxSpeakSheetView: View {
    enum Scene: Hashable {
        case a
        case b
        case c
        case unlock
        case faster
        /// One of the Speak Anywhere shortcut steps.
        case speakAnywhere(SpeakAnywhereSetupPage)
        case paste

        /// Whether the scene is one of the shortcut steps' instructional videos.
        var isShortcutVideo: Bool {
            if case .speakAnywhere(let page) = self {
                return page.videoAsset != nil
            }
            return false
        }
    }

    struct IntroPresentation {
        let displayedScenes: [Scene]
        let initialScene: Scene
        let sceneCTitleOverride: String?
        let hidesSetupSceneWhenReady: Bool

        /// The intro for someone new to Speak, with the Speak Anywhere steps this device shows.
        static var full: IntroPresentation {
            full(speakAnywherePages: SpeakAnywhereSetupPage.available)
        }

        /// What people who already had Speak see once, with the Speak Anywhere steps this device shows.
        static var fasterIntroduction: IntroPresentation {
            fasterIntroduction(speakAnywherePages: SpeakAnywhereSetupPage.available)
        }

        /// Speak's own pages, then the Speak Anywhere steps and the paste page.
        static func full(speakAnywherePages: [SpeakAnywhereSetupPage]) -> IntroPresentation {
            IntroPresentation(
                displayedScenes: [.a, .b, .c] + setupScenes(speakAnywherePages: speakAnywherePages),
                initialScene: .a,
                sceneCTitleOverride: nil,
                hidesSetupSceneWhenReady: false
            )
        }

        /// The faster page, then the Speak Anywhere steps and the paste page.
        static func fasterIntroduction(speakAnywherePages: [SpeakAnywhereSetupPage]) -> IntroPresentation {
            IntroPresentation(
                displayedScenes: [.faster] + setupScenes(speakAnywherePages: speakAnywherePages),
                initialScene: .faster,
                sceneCTitleOverride: nil,
                hidesSetupSceneWhenReady: false
            )
        }

        /// The Speak Anywhere steps with the paste page before the try-it page, so trying the
        /// shortcut is the last thing a sheet asks for. Without a try-it page the paste page is last.
        private static func setupScenes(speakAnywherePages: [SpeakAnywhereSetupPage]) -> [Scene] {
            let tryItPages = speakAnywherePages.filter { $0 == .tryIt }
            let stepsBeforeTryIt = speakAnywherePages.filter { $0 != .tryIt }
            return stepsBeforeTryIt.map(Scene.speakAnywhere) + [.paste] + tryItPages.map(Scene.speakAnywhere)
        }
    }

    private enum Layout {
        static let closeButtonSize: CGFloat = 36
        static let closeButtonInset: CGFloat = 7
        /// The strip across the top of the sheet that holds the close button.
        static let closeButtonRowHeight = closeButtonInset + closeButtonSize
    }

    enum Mode {
        case intro(
            presentation: IntroPresentation = .full,
            onTryNow: () -> Void,
            onDismiss: () -> Void
        )
        case unlock(onDismiss: () -> Void)
    }

    @Environment(\.appHaptics) var appHaptics
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var pocketTTSModelManager: PocketTTSModelManager
    @EnvironmentObject private var settingsStore: AppSettingsStore
    @EnvironmentObject private var ttsPurchaseController: TTSPurchaseController
    @EnvironmentObject private var ttsPreviewPlayer: TTSPreviewPlayer
    @StateObject var speakAnywhereSetup = SpeakAnywhereSetupController()
    @State private var selectedScene = Scene.a
    @State private var buttonOpacity: Double = 0
    @State private var tabViewOpacity: Double = 0
    @State private var animationTask: Task<Void, Never>?
    @State private var pendingDownloadConfirmation: PendingDownloadConfirmation?
    @State private var hasOpenedPasteSettings = false
    @State private var hasReturnedFromPasteSettings = false
    @State private var bottomBarHeight: CGFloat = 0

    let mode: Mode

    private var displayedScenes: [Scene] {
        KeyVoxSpeakFlowRules.displayedScenes(
            for: mode,
            isReadyForSelectedVoice: pocketTTSModelManager.isReady(for: settingsStore.ttsVoice)
        )
    }

    private var initialScene: Scene {
        switch mode {
        case .intro(let presentation, _, _):
            presentation.initialScene
        case .unlock:
            .unlock
        }
    }

    private var introSceneCTitleOverride: String? {
        switch mode {
        case .intro(let presentation, _, _):
            return presentation.sceneCTitleOverride
        case .unlock:
            return nil
        }
    }

    private var showsPageIndicator: Bool {
        displayedScenes.count > 1
    }

    private var selectedSceneIndex: Int {
        displayedScenes.firstIndex(of: selectedScene) ?? 0
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.screenBackground
                    .ignoresSafeArea()

                ZStack(alignment: .bottom) {
                    // The pages run behind the dots and the button. Every page stops above
                    // them except a shortcut video, which runs on behind them as it does in
                    // the dictation shortcut guide. The pager stays inside the safe area:
                    // reaching under it stops the bottom button from turning the page.
                    TabView(selection: $selectedScene) {
                        ForEach(displayedScenes, id: \.self) { scene in
                            page(for: scene)
                                .tag(scene)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .opacity(tabViewOpacity)

                    VStack(spacing: 0) {
                        if showsPageIndicator {
                            AppPageIndicator(
                                pageCount: displayedScenes.count,
                                selectedIndex: selectedSceneIndex,
                                onSelectPage: selectPage
                            )
                            .padding(.bottom, 11)
                            .frame(maxWidth: .infinity)
                            // Shown with the bottom button, the last step of the sheet's entrance,
                            // so the dots never appear before the page they describe.
                            .opacity(buttonOpacity)
                        }

                        bottomActions
                        .appSheetBottomPadding(20)
                        .opacity(buttonOpacity)
                    }
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        bottomBarHeight = height
                    }
                }

                VStack {
                    HStack {
                        Spacer()

                        Button(action: dismissSheet) {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.58))
                                .frame(width: Layout.closeButtonSize, height: Layout.closeButtonSize)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(String(localized: "Close", comment: "VoiceOver label for the button that closes the KeyVox Speak sheet."))
                        .buttonStyle(.plain)
                        .padding(.top, Layout.closeButtonInset)
                        .padding(.trailing, Layout.closeButtonInset)
                    }

                    Spacer()
                }
            }
            .navigationTitle("")
            .downloadConfirmation($pendingDownloadConfirmation, onConfirm: performDownloadConfirmation)
        }
        .speakAnywhereSetupErrorAlert(speakAnywhereSetup)
        .interactiveDismissDisabled()
        .onAppear {
            selectedScene = initialScene
            startButtonAnimation()
        }
        .onChange(of: scenePhase, initial: false) { _, newPhase in
            guard newPhase == .active, hasOpenedPasteSettings else { return }
            hasReturnedFromPasteSettings = true
        }
        .onChange(of: pocketTTSModelManager.sharedModelInstallState, initial: false) { _, _ in
            syncSelectedSceneWithAvailableScenes()
        }
        .onChange(of: pocketTTSModelManager.installState(for: settingsStore.ttsVoice), initial: false) { _, _ in
            syncSelectedSceneWithAvailableScenes()
        }
        .onDisappear {
            ttsPreviewPlayer.stop()
            animationTask?.cancel()
            animationTask = nil
            
            if case .unlock(let onDismiss) = mode {
                onDismiss()
            }
        }
    }

    private var isUnlockMode: Bool {
        if case .unlock = mode { return true }
        return false
    }

    @ViewBuilder
    private var bottomActions: some View {
        VStack(spacing: 8) {
            switch mode {
            case .intro(_, let onTryNow, _):
                AppActionButton(
                    title: introActionTitle,
                    style: .primary,
                    fillsWidth: true,
                    size: .compact,
                    fontSize: 22,
                    isEnabled: isIntroActionEnabled,
                    action: {
                        handleIntroAction(onTryNow: onTryNow)
                    }
                )
            case .unlock:
                AppActionButton(
                    title: purchaseButtonTitle,
                    style: .primary,
                    fillsWidth: true,
                    size: .compact,
                    fontSize: 22,
                    isEnabled: ttsPurchaseController.isStoreActionInFlight == false,
                    action: purchaseUnlock
                )

                Button(action: restorePurchases) {
                    Text("Restore Purchases", comment: "Button on the KeyVox Speak unlock sheet that restores previous App Store purchases.")
                        .font(.appFont(14, variant: .light))
                        .foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .disabled(ttsPurchaseController.isStoreActionInFlight)
            }
        }
        .padding(.horizontal, 20)
    }

    /// A shortcut video starts under the close button's row, the way it starts under the
    /// navigation bar in the dictation shortcut guide, and runs on behind the dots and the
    /// button. Every other page uses that row and stops above the dots and the button.
    private func page(for scene: Scene) -> some View {
        sceneView(for: scene)
            .padding(.top, scene.isShortcutVideo ? Layout.closeButtonRowHeight : 0)
            .padding(.bottom, scene.isShortcutVideo ? 0 : bottomBarHeight)
    }

    private var purchaseButtonTitle: String {
        if ttsPurchaseController.isTTSUnlocked {
            return String(localized: "Unlocked", comment: "Purchase button title on the KeyVox Speak unlock sheet after the purchase.")
        }

        if let unlockProduct = ttsPurchaseController.unlockProduct {
            return String(localized: "Unlock \(unlockProduct.displayPrice)", comment: "Purchase button title on the KeyVox Speak unlock sheet. The placeholder is the price.")
        }

        return String(localized: "Unlock", comment: "Purchase button title on the KeyVox Speak unlock sheet while the price is loading.")
    }

    private var introActionTitle: String {
        if showsPasteSettingsAction {
            return String(localized: "Open Settings", comment: "Button on the KeyVox Speak paste setup page that opens KeyVox's page in Settings. Use Apple's official name for Settings in this language.")
        }

        // A shortcut step that ends the sheet, as the try-it page does, shows the sheet's
        // finishing button instead.
        if case .speakAnywhere(let page) = selectedScene, nextIntroScene != nil {
            return SpeakAnywhereSetupCopy.title(for: speakAnywhereGuidedAction(for: page))
        }

        if nextIntroScene != nil {
            return selectedScene == .a ? String(localized: "Get Started", comment: "Button on the first page of the KeyVox Speak intro.") : String(localized: "Next", comment: "Button that moves to the next page of the KeyVox Speak intro.")
        }

        let finishingScene = KeyVoxSpeakFlowRules.finishingScene(in: displayedScenes)
        return finishingScene == .c ? String(localized: "Try Now", comment: "Button on the last KeyVox Speak intro page that closes the intro and starts Speak.") : String(localized: "Speak Now", comment: "Button on the last KeyVox Speak intro page that closes the intro and starts Speak.")
    }

    private var showsPasteSettingsAction: Bool {
        KeyVoxSpeakFlowRules.showsPasteSettingsAction(
            selectedScene: selectedScene,
            hasReturnedFromPasteSettings: hasReturnedFromPasteSettings
        )
    }

    /// Setup's own page, and the finishing button of a sheet that includes setup, wait for the
    /// voice; opening Settings never does.
    private var isIntroActionEnabled: Bool {
        if selectedScene == .c {
            return isReadyForSelectedVoice
        }
        let finishesSetup = showsPasteSettingsAction == false
            && nextIntroScene == nil
            && KeyVoxSpeakFlowRules.finishingScene(in: displayedScenes) == .c
        return finishesSetup == false || isReadyForSelectedVoice
    }

    private var isReadyForSelectedVoice: Bool {
        pocketTTSModelManager.isReady(for: settingsStore.ttsVoice)
    }

    private var nextIntroScene: Scene? {
        guard let currentIndex = displayedScenes.firstIndex(of: selectedScene) else {
            return nil
        }

        let nextIndex = displayedScenes.index(after: currentIndex)
        guard nextIndex < displayedScenes.endIndex else {
            return nil
        }

        return displayedScenes[nextIndex]
    }

    @ViewBuilder
    private func sceneView(for scene: Scene) -> some View {
        switch scene {
        case .a:
            KeyVoxSpeakSceneAView(isVisible: selectedScene == .a)
        case .b:
            KeyVoxSpeakSceneBView(isVisible: selectedScene == .b, isUnlockContext: isUnlockMode)
        case .c:
            KeyVoxSpeakSceneCView(
                isVisible: selectedScene == .c,
                isUnlockContext: isUnlockMode,
                titleOverride: introSceneCTitleOverride,
                onDownloadRequested: { pendingDownloadConfirmation = $0 }
            )
        case .unlock:
            KeyVoxSpeakUnlockScene(isVisible: selectedScene == .unlock)
        case .faster:
            KeyVoxSpeakFasterSceneView(isVisible: selectedScene == .faster)
        case .speakAnywhere(let page):
            SpeakAnywhereSetupPageView(page: page, isActive: selectedScene == scene)
        case .paste:
            KeyVoxSpeakPasteSceneView(isVisible: selectedScene == .paste)
        }
    }

    private func purchaseUnlock() {
        guard ttsPurchaseController.isTTSUnlocked == false else { return }

        appHaptics.light()
        Task {
            await ttsPurchaseController.purchaseTTSUnlock()
        }
    }

    private func restorePurchases() {
        appHaptics.light()
        Task {
            await ttsPurchaseController.restorePurchases()
        }
    }

    private func handleIntroAction(onTryNow: () -> Void) {
        if showsPasteSettingsAction {
            openPasteSettings()
            return
        }

        if case .speakAnywhere(let page) = selectedScene, performSpeakAnywhereStepAction(for: page) {
            return
        }

        guard let nextIntroScene else {
            onTryNow()
            return
        }

        advanceIntro(to: nextIntroScene)
    }

    private func openPasteSettings() {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier,
              let url = URL(string: "App-prefs:\(bundleIdentifier)") else {
            return
        }

        appHaptics.light()
        hasOpenedPasteSettings = true
        UIApplication.shared.open(url)
    }

    private func selectPage(at index: Int) {
        guard displayedScenes.indices.contains(index), displayedScenes[index] != selectedScene else { return }
        advanceIntro(to: displayedScenes[index])
    }

    private func advanceIntro(to scene: Scene) {
        guard displayedScenes.contains(scene) else { return }
        appHaptics.light()
        withAnimation(.easeInOut(duration: 0.22)) {
            selectedScene = scene
        }
    }

    private func performDownloadConfirmation(_ confirmation: PendingDownloadConfirmation) {
        switch confirmation {
        case .dictationModel, .keyVoxVibesAI:
            break
        case .sharedTTSModel:
            pocketTTSModelManager.downloadSharedModel()
        case .ttsVoice(let voice):
            pocketTTSModelManager.downloadVoice(voice)
        case .ttsVoiceWithSharedModel(let voice):
            pocketTTSModelManager.installVoiceEnsuringSharedModel(voice)
        }
    }

    private func dismissSheet() {
        appHaptics.light()
        switch mode {
        case .intro(_, _, let onDismiss):
            onDismiss()
        case .unlock(let onDismiss):
            onDismiss()
        }
    }

    private func syncSelectedSceneWithAvailableScenes() {
        selectedScene = KeyVoxSpeakFlowRules.syncedSelectedScene(
            currentScene: selectedScene,
            displayedScenes: displayedScenes,
            mode: mode
        )
    }

    private func startButtonAnimation() {
        buttonOpacity = 0
        tabViewOpacity = 0
        animationTask?.cancel()

        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.easeIn(duration: 0.4)) {
                tabViewOpacity = 1.0
            }

            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }

            withAnimation(.easeIn(duration: 0.4)) {
                buttonOpacity = 1.0
            }
        }
    }
}
