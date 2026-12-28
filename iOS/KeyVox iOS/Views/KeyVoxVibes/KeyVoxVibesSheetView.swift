import Foundation
import KeyVoxStyleRewrite
import SwiftUI

struct KeyVoxVibesSheetView: View {
    enum Scene: Hashable {
        /// What got better, for people who already know Vibes.
        case update(hasPurchasedVibes: Bool)
        case a
        case b
        case c
    }

    struct IntroPresentation: Equatable {
        let displayedScenes: [Scene]
        let initialScene: Scene

        static let full = IntroPresentation(displayedScenes: [.a, .b, .c], initialScene: .a)
        static let usageOnly = IntroPresentation(displayedScenes: [.b], initialScene: .b)
        static let modelSetup = IntroPresentation(displayedScenes: [.a, .b, .c], initialScene: .c)

        /// Leads on to the download page only when there is something to download.
        static func update(hasPurchasedVibes: Bool, isVibesAIInstalled: Bool) -> IntroPresentation {
            let updateScene = Scene.update(hasPurchasedVibes: hasPurchasedVibes)
            return IntroPresentation(
                displayedScenes: isVibesAIInstalled ? [updateScene] : [updateScene, .c],
                initialScene: updateScene
            )
        }

        var showsUpdate: Bool {
            displayedScenes.contains { scene in
                if case .update = scene { return true }
                return false
            }
        }
    }

    enum Mode {
        case intro(presentation: IntroPresentation = .full, onTryNow: () -> Void, onDismiss: () -> Void)
        case info(presentation: IntroPresentation = .usageOnly, onDismiss: () -> Void)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject private var settingsStore: AppSettingsStore
    @EnvironmentObject private var localRewriteModelManager: LocalRewriteModelManager
    @State private var pendingDownloadConfirmation: PendingDownloadConfirmation?
    @State private var selectedScene = Scene.a
    @State private var buttonOpacity: Double = 0
    @State private var tabViewOpacity: Double = 0
    @State private var animationTask: Task<Void, Never>?

    let mode: Mode

    private var displayedScenes: [Scene] {
        switch mode {
        case .intro(let presentation, _, _):
            presentation.displayedScenes
        case .info(let presentation, _):
            presentation.displayedScenes
        }
    }

    private var initialScene: Scene {
        switch mode {
        case .intro(let presentation, _, _):
            presentation.initialScene
        case .info(let presentation, _):
            presentation.initialScene
        }
    }

    private var selectedSceneIndex: Int {
        displayedScenes.firstIndex(of: selectedScene) ?? 0
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.screenBackground
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    TabView(selection: $selectedScene) {
                        ForEach(displayedScenes, id: \.self) { scene in
                            sceneView(for: scene)
                                .tag(scene)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .opacity(tabViewOpacity)

                    if displayedScenes.count > 1 {
                        AppPageIndicator(
                            pageCount: displayedScenes.count,
                            selectedIndex: selectedSceneIndex,
                            onSelectPage: selectScene(at:)
                        )
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        // Shown with the bottom button, the last step of the sheet's entrance,
                        // so the dots never appear before the page they describe.
                        .opacity(buttonOpacity)
                    }

                    bottomActions
                        .appSheetBottomPadding(20)
                        .opacity(buttonOpacity)
                }

                VStack {
                    HStack {
                        Spacer()

                        Button(action: dismissSheet) {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.58))
                                .frame(width: 36, height: 36)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(String(localized: "Close", comment: "VoiceOver label for the button that closes the KeyVox Vibes sheet."))
                        .buttonStyle(.plain)
                        .padding(.top, 7)
                        .padding(.trailing, 7)
                    }

                    Spacer()
                }
            }
            .navigationTitle("")
            .downloadConfirmation($pendingDownloadConfirmation, onConfirm: performDownloadConfirmation)
        }
        .interactiveDismissDisabled()
        .onAppear {
            selectedScene = initialScene
            startButtonAnimation()
        }
        .onDisappear {
            animationTask?.cancel()
            animationTask = nil
            if case .info(_, let onDismiss) = mode {
                onDismiss()
            }
        }
    }

    @ViewBuilder
    private var bottomActions: some View {
        switch mode {
        case .intro(_, let onTryNow, _):
            VStack(spacing: 8) {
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
            }
            .padding(.horizontal, 20)
            .background(AppTheme.screenBackground)
        case .info:
            VStack(spacing: 8) {
                AppActionButton(
                    title: String(localized: "Vibe Now", comment: "Button on the KeyVox Vibes sheet that closes it so the user can start using Vibes. Vibe is a brand name and stays in English."),
                    style: .primary,
                    fillsWidth: true,
                    size: .compact,
                    fontSize: 22,
                    action: dismissSheet
                )
            }
            .padding(.horizontal, 20)
            .background(AppTheme.screenBackground)
        }
    }

    private var isVibesAIReady: Bool {
        localRewriteModelManager.isModelReady()
    }

    private var introActionTitle: String {
        if case .update = selectedScene {
            return String(localized: "Let's go!", comment: "Button on the KeyVox Vibes page telling people who already know Vibes that it got better. It opens the download page, or closes the sheet when Vibes AI is already installed.")
        }

        guard isVibesAIReady == false else {
            return String(localized: "Try Now", comment: "Button on the KeyVox Vibes intro that closes it so the user can try Vibes.")
        }

        switch selectedScene {
        case .update, .a:
            return String(localized: "Get Started", comment: "Button on the first page of the KeyVox Vibes intro.")
        case .b:
            return String(localized: "Next", comment: "Button that moves to the next page of the KeyVox Vibes intro.")
        case .c:
            return String(localized: "Try Now", comment: "Button on the KeyVox Vibes intro that closes it so the user can try Vibes.")
        }
    }

    private var isIntroActionEnabled: Bool {
        isVibesAIReady || selectedScene != .c
    }

    private func handleIntroAction(onTryNow: () -> Void) {
        guard isVibesAIReady == false else {
            onTryNow()
            return
        }

        switch selectedScene {
        case .a:
            showScene(.b)
        case .update, .b:
            showScene(.c)
        case .c:
            break
        }
    }

    private func showScene(_ scene: Scene) {
        guard displayedScenes.contains(scene) else { return }
        appHaptics.light()
        withAnimation(.easeInOut(duration: 0.22)) {
            selectedScene = scene
        }
    }

    private func selectScene(at index: Int) {
        guard displayedScenes.indices.contains(index) else { return }
        let scene = displayedScenes[index]
        guard scene != selectedScene else { return }
        showScene(scene)
    }

    @ViewBuilder
    private func sceneView(for scene: Scene) -> some View {
        switch scene {
        case .update(let hasPurchasedVibes):
            KeyVoxVibesUpdateSceneView(isVisible: selectedScene == scene, hasPurchasedVibes: hasPurchasedVibes)
        case .a:
            KeyVoxVibesSceneAView(
                isVisible: selectedScene == .a,
                dictationModel: settingsStore.activeDictationProvider.styleRewriteDictationModel
            )
        case .b:
            KeyVoxVibesSceneBView(isVisible: selectedScene == .b)
        case .c:
            KeyVoxVibesSceneCView(
                isVisible: selectedScene == .c,
                onDownloadRequested: { pendingDownloadConfirmation = $0 }
            )
        }
    }

    private func performDownloadConfirmation(_ confirmation: PendingDownloadConfirmation) {
        switch confirmation {
        case .keyVoxVibesAI:
            localRewriteModelManager.downloadModel()
        case .dictationModel, .sharedTTSModel, .ttsVoice, .ttsVoiceWithSharedModel:
            break
        }
    }

    private func dismissSheet() {
        appHaptics.light()
        switch mode {
        case .intro(_, _, let onDismiss):
            onDismiss()
        case .info:
            dismiss()
        }
    }

    private func startButtonAnimation() {
        buttonOpacity = 0
        tabViewOpacity = 0
        animationTask?.cancel()

        animationTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(0.2))

                withAnimation(.easeIn(duration: 0.4)) {
                    tabViewOpacity = 1
                }

                try await Task.sleep(for: .seconds(0.5))

                withAnimation(.easeIn(duration: 0.4)) {
                    buttonOpacity = 1
                }
            } catch is CancellationError {
                return
            } catch {
                return
            }
        }
    }
}
