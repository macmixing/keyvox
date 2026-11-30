import Foundation
import SwiftUI

struct MainTabView: View {
    enum Edge {
        case leading
        case trailing
    }

    private enum Swipe {
        static let minimumDistance: CGFloat = 20
        static let threshold: CGFloat = 50
        static let edgeInset: CGFloat = 24
    }

    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject var modelManager: ModelManager
    @EnvironmentObject var pocketTTSModelManager: PocketTTSModelManager
    @EnvironmentObject var localRewriteModelManager: LocalRewriteModelManager
    @EnvironmentObject private var onboardingStore: OnboardingStore
    @EnvironmentObject private var ttsManager: TTSManager
    @EnvironmentObject private var ttsPurchaseController: TTSPurchaseController
    @EnvironmentObject private var keyVoxVibesPurchaseController: KeyVoxVibesPurchaseController
    @EnvironmentObject private var keyVoxVibesIntroController: KeyVoxVibesIntroController
    @EnvironmentObject private var appTabRouter: AppTabRouter
    @State private var pendingDeletionConfirmation: SettingsPendingDeletionConfirmation?
    @State private var pendingDownloadConfirmation: PendingDownloadConfirmation?
    @State private var pendingModelUpdatePrompt: PendingModelUpdatePrompt?
    @State private var hasPresentedModelUpdatePrompt = false
    @State private var settingsPath: [SettingsDestination] = []
    @AppStorage(
        UserDefaultsKeys.App.dismissedDictationModelUpdatePromptID,
        store: SharedPaths.appGroupUserDefaults()
    ) private var dismissedModelUpdatePromptID = ""

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                tabContent
                    .tabBarMinimizeBehavior(.automatic)
                    .tint(.yellow)
            } else {
                tabContent
                    .tint(.yellow)
            }
        }
        .settingsDeletionConfirmation($pendingDeletionConfirmation, onConfirm: performDeletionConfirmation)
        .downloadConfirmation($pendingDownloadConfirmation, onConfirm: performDownloadConfirmation)
        .modelUpdatePrompt(
            $pendingModelUpdatePrompt,
            onDownload: performModelUpdatePromptDownload,
            onLater: dismissModelUpdatePromptPermanently
        )
        .blocksAppReviewRequest(hasReviewBlockingPresentation)
        .sheet(
            isPresented: Binding(
                get: { canPresentFeatureSheets && ttsPurchaseController.isUnlockSheetPresented },
                set: { isPresented in
                    if isPresented == false {
                        ttsPurchaseController.dismissUnlockSheet()
                    }
                }
            )
        ) {
            TTSUnlockSheetView()
                .environmentObject(ttsPurchaseController)
        }
        .sheet(
            isPresented: Binding(
                get: { canPresentExplicitVibesSheet && keyVoxVibesPurchaseController.sheetPresentation != nil },
                set: { isPresented in
                    if isPresented == false {
                        keyVoxVibesPurchaseController.dismissSheet()
                    }
                }
            )
        ) {
            switch keyVoxVibesPurchaseController.sheetPresentation {
            case .intro(let presentation):
                KeyVoxVibesSheetView(
                    mode: .intro(
                        presentation: presentation,
                        onTryNow: {
                            keyVoxVibesIntroController.dismiss()
                            keyVoxVibesPurchaseController.startTrial()
                        },
                        onDismiss: {
                            keyVoxVibesIntroController.dismiss()
                            keyVoxVibesPurchaseController.dismissSheet()
                        }
                    )
                )
                    .environmentObject(keyVoxVibesPurchaseController)
            case .info(let presentation):
                KeyVoxVibesSheetView(
                    mode: .info(
                        presentation: presentation,
                        onDismiss: {
                            keyVoxVibesPurchaseController.dismissSheet()
                        }
                    )
                )
                    .environmentObject(keyVoxVibesPurchaseController)
            case .unlock(let initialScene, let primaryAction):
                KeyVoxVibesUnlockSheetView(initialScene: initialScene, primaryAction: primaryAction)
                    .environmentObject(keyVoxVibesPurchaseController)
            case .none:
                KeyVoxVibesUnlockSheetView()
                    .environmentObject(keyVoxVibesPurchaseController)
            }
        }
        .onChange(of: selectedTab, initial: false) { oldTab, _ in
            if oldTab == .settings {
                settingsPath = []
            }
        }
        .onChange(of: appTabRouter.settingsPathRequest) { _, request in
            guard let request else { return }
            settingsPath = request.path
        }
        .onChange(of: selectedTab, initial: false) { oldTab, newTab in
            guard appTabRouter.consumeShouldSuppressNextSelectionHaptic() == false else {
                return
            }

            if let event = MainTabHapticsDecision.eventForSelectionChange(previous: oldTab, current: newTab) {
                appHaptics.emit(event)
            }
        }
        .task {
            presentModelUpdatePromptIfNeeded()
        }
        .onReceive(modelManager.$modelStates) { _ in
            presentModelUpdatePromptIfNeeded()
        }
    }

    private var tabContent: some View {
        TabView(selection: $appTabRouter.selectedTab) {
            NavigationStack {
                tabRoot(for: .home) {
                    HomeTabView(pendingDownloadConfirmation: $pendingDownloadConfirmation)
                }
            }
                .tabItem {
                    Label(String(localized: "Home", comment: "Name of the app's Home tab, used as its screen title."), systemImage: "house.fill")
                }
                .tag(ContainingAppTab.home)

            NavigationStack {
                tabRoot(for: .dictionary) {
                    DictionaryTabView(isActive: selectedTab == .dictionary)
                }
            }
                .tabItem {
                    Label(String(localized: "Dictionary", comment: "Name of the app's Dictionary tab, where the user manages custom words. Used as its screen title."), systemImage: "text.book.closed.fill")
                }
                .tag(ContainingAppTab.dictionary)

            NavigationStack {
                tabRoot(for: .style) {
                    StyleTabView()
                }
            }
                .tabItem {
                    Label(String(localized: "Style", comment: "Name of the app's Style tab, where the user picks formatting and Vibes options. Used as its screen title."), systemImage: "scribble.variable")
                }
                .tag(ContainingAppTab.style)

            NavigationStack(path: $settingsPath) {
                tabRoot(for: .settings) {
                    SettingsTabView(
                        pendingDeletionConfirmation: $pendingDeletionConfirmation,
                        pendingDownloadConfirmation: $pendingDownloadConfirmation,
                        navigationPath: $settingsPath
                    )
                }
            }
                // Pages round their corners while they slide between screens; this fills
                // what shows through with the app background instead of the tab's black backing.
                .background(AppTheme.screenBackground.ignoresSafeArea())
                .tabItem {
                    Label(String(localized: "Settings", comment: "Name of the app's Settings tab, used as its screen title."), systemImage: "gearshape.fill")
                }
                .tag(ContainingAppTab.settings)
        }
    }

    private func tabRoot<Content: View>(
        for tab: ContainingAppTab,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .overlay {
                if UserDefaults.standard.bool(forKey: "ScreenshotBlankContent") {
                    AppTheme.screenBackground.ignoresSafeArea()
                }
            }
            .overlay(alignment: .leading) {
                edgeSwipeCatcher(for: .leading)
            }
            .overlay(alignment: .trailing) {
                edgeSwipeCatcher(for: .trailing)
            }
            .navigationTitle(tab == .home || UserDefaults.standard.bool(forKey: "ScreenshotBlankContent") ? "" : tab.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarContent(selectedTab: tab)
            }
    }

    private func edgeSwipeCatcher(for edge: Edge) -> some View {
        Color.clear
            .frame(width: Swipe.edgeInset)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: Swipe.minimumDistance)
                    .onEnded { value in
                        handleTabSwipe(value, edge: edge)
                    }
            )
    }

    private func handleTabSwipe(_ value: DragGesture.Value, edge: Edge) {
        let horizontalDistance = value.translation.width
        let verticalDistance = value.translation.height

        guard abs(horizontalDistance) > abs(verticalDistance) else {
            return
        }

        if edge == .trailing,
           horizontalDistance <= -Swipe.threshold,
           let nextTab = selectedTab.next {
            appTabRouter.selectedTab = nextTab
        } else if edge == .leading,
                  horizontalDistance >= Swipe.threshold,
                  let previousTab = selectedTab.previous {
            appTabRouter.selectedTab = previousTab
        } else if let event = MainTabHapticsDecision.eventForEdgeSwipeAttempt(
            currentTab: selectedTab,
            edge: edge,
            horizontalDistance: horizontalDistance
        ) {
            appHaptics.emit(event)
        }
    }

    private func performDeletionConfirmation(_ confirmation: SettingsPendingDeletionConfirmation) {
        switch confirmation {
        case .dictationModel(let modelID):
            modelManager.deleteModel(withID: modelID)
        case .keyVoxVibesAI:
            localRewriteModelManager.deleteModel()
        case .sharedTTSModel:
            pocketTTSModelManager.deleteSharedModel()
        case .ttsVoice(let voice):
            pocketTTSModelManager.deleteVoice(voice)
        case .learnedWords(let scope):
            KeyboardTypingMemoryReset.reset(scope)
        }
    }

    private func performDownloadConfirmation(_ confirmation: PendingDownloadConfirmation) {
        switch confirmation {
        case .dictationModel(let modelID):
            modelManager.downloadModel(withID: modelID)
        case .keyVoxVibesAI:
            localRewriteModelManager.downloadModel()
        case .sharedTTSModel:
            pocketTTSModelManager.downloadSharedModel()
        case .ttsVoice(let voice):
            pocketTTSModelManager.downloadVoice(voice)
        case .ttsVoiceWithSharedModel(let voice):
            pocketTTSModelManager.installVoiceEnsuringSharedModel(voice)
        }
    }

    private func performModelUpdatePromptDownload(_ prompt: PendingModelUpdatePrompt) {
        switch prompt {
        case .parakeetArtifactUpdate:
            appTabRouter.openSettingsModelSection()
            modelManager.repairModelIfNeeded(for: .parakeetTdtV3)
        }
    }

    private func dismissModelUpdatePromptPermanently(_ prompt: PendingModelUpdatePrompt) {
        dismissedModelUpdatePromptID = prompt.id
    }

    private func presentModelUpdatePromptIfNeeded() {
        let prompt = PendingModelUpdatePrompt.parakeetArtifactUpdate
        guard hasPresentedModelUpdatePrompt == false,
              pendingModelUpdatePrompt == nil,
              dismissedModelUpdatePromptID != prompt.id,
              modelManager.requiresArtifactUpdate(for: .parakeetTdtV3) else {
            return
        }

        hasPresentedModelUpdatePrompt = true
        pendingModelUpdatePrompt = prompt
    }

    private var selectedTab: ContainingAppTab {
        appTabRouter.selectedTab
    }

    private var canPresentFeatureSheets: Bool {
        onboardingStore.shouldShowOnboarding == false
            && onboardingStore.hasCompletedOnboardingThisLaunch == false
            && ttsManager.isPlaybackPreparationViewPresented == false
    }

    private var canPresentExplicitVibesSheet: Bool {
        onboardingStore.shouldShowOnboarding == false
            && ttsManager.isPlaybackPreparationViewPresented == false
    }

    private var hasReviewBlockingPresentation: Bool {
        pendingDeletionConfirmation != nil
            || pendingDownloadConfirmation != nil
            || pendingModelUpdatePrompt != nil
    }

}

#Preview {
    MainTabView()
        .environmentObject(AppServiceRegistry.shared.transcriptionManager)
        .environmentObject(AppServiceRegistry.shared.modelManager)
        .environmentObject(AppServiceRegistry.shared.pocketTTSModelManager)
        .environmentObject(AppServiceRegistry.shared.localRewriteModelManager)
        .environmentObject(AppServiceRegistry.shared.appTabRouter)
        .environmentObject(AppServiceRegistry.shared.settingsStore)
        .environmentObject(AppServiceRegistry.shared.onboardingStore)
        .environmentObject(AppServiceRegistry.shared.weeklyWordStatsStore)
        .environmentObject(AppServiceRegistry.shared.dictionaryStore)
        .environmentObject(AppServiceRegistry.shared.audioModeCoordinator)
        .environmentObject(AppServiceRegistry.shared.ttsManager)
        .environmentObject(AppServiceRegistry.shared.ttsPurchaseController)
        .environmentObject(AppServiceRegistry.shared.keyVoxVibesPurchaseController)
        .environmentObject(AppServiceRegistry.shared.keyVoxVibesIntroController)
}
