import Combine
import Foundation
import SwiftUI
import UIKit

struct OnboardingKeyboardTourScreen: View {
    private enum Metrics {
        static let inputBarBottomSpacing: CGFloat = 16
        static let sceneATextBoxSpacing: CGFloat = 20
        static let maximumDynamicTypeSize: DynamicTypeSize = .accessibility1
        static let topBarTitleSpacing: CGFloat = 8
        static let boxGuidanceFadeDuration: Double = 0.2
    }

    private enum TourSceneDirection {
        case forward
        case backward
        case none
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appHaptics) private var appHaptics
    @EnvironmentObject private var onboardingStore: OnboardingStore
    @EnvironmentObject private var transcriptionManager: TranscriptionManager
    @State private var text = ""
    @State private var tourState = OnboardingKeyboardTourState()
    @State private var previousScene = OnboardingKeyboardTourState.Scene.a
    @State private var isInputBarVisible = true
    @State private var inputBarHeight: CGFloat = 0
    @StateObject private var keyboardObserver = KeyboardObserver()
    @StateObject private var keyboardAccessProbe: OnboardingKeyboardAccessProbe

    @MainActor
    init(keyboardAccessProbe: OnboardingKeyboardAccessProbe? = nil) {
        let resolvedKeyboardAccessProbe = keyboardAccessProbe ?? OnboardingKeyboardAccessProbe()
        _keyboardAccessProbe = StateObject(wrappedValue: resolvedKeyboardAccessProbe)
    }

    var body: some View {
        GeometryReader { geometry in
            AppTheme.screenBackground
                .ignoresSafeArea()
                .overlay {
                    // Keep scene content on its own overlay layer so it cannot
                    // participate in the input bar's layout when scene copy grows.
                    sceneContent(for: geometry)
                        .dynamicTypeSize(...Metrics.maximumDynamicTypeSize)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                        .padding(.horizontal, AppTheme.screenPadding)
                }
                .overlay(alignment: .bottom) {
                    if isInputBarVisible {
                        inputBar(for: geometry)
                            .padding(.horizontal, AppTheme.screenPadding)
                            .padding(.bottom, Metrics.inputBarBottomSpacing)
                            .offset(y: -keyboardLift(for: geometry))
                            .transition(.opacity)
                    }
                }
        }
        .safeAreaInset(edge: .top) {
            Group {
                if tourState.scene == .a {
                    topBarTitleView
                } else {
                    // The title stays centered while it fits beside Finish; otherwise it centers
                    // in the room left of Finish, so the two never touch.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 0) {
                            finishButton
                                .hidden()
                                .accessibilityHidden(true)
                            Spacer(minLength: Metrics.topBarTitleSpacing)
                            topBarTitleView
                            Spacer(minLength: Metrics.topBarTitleSpacing)
                            finishButton
                        }

                        HStack(spacing: Metrics.topBarTitleSpacing) {
                            topBarTitleView
                                .frame(maxWidth: .infinity)
                            finishButton
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, AppTheme.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(AppTheme.screenBackground.opacity(0.98))
        }
        .ignoresSafeArea(.keyboard)
        .task {
            tourState = OnboardingKeyboardTourState()
            previousScene = tourState.scene
            isInputBarVisible = true
            keyboardAccessProbe.refresh()
            syncKeyboardPresentationState()
        }
        .onChange(of: scenePhase, initial: false) { _, newPhase in
            guard newPhase == .active else { return }
            keyboardAccessProbe.refresh()
            syncKeyboardPresentationState()
        }
        .onChange(of: keyboardObserver.keyboardHeight, initial: false) { _, newHeight in
            guard newHeight > 0 else { return }
            refreshAfterKeyboardPresentation()
        }
        .onReceive(transcriptionManager.$lastTranscriptionText.dropFirst()) { latestTranscription in
            handleLatestTranscription(latestTranscription)
        }
        .onChange(of: tourState.scene, initial: false) { oldScene, newScene in
            guard oldScene != newScene else { return }
            previousScene = oldScene
        }
    }

    private var topBarTitleView: some View {
        ZStack {
            if let topBarTitle {
                Text(topBarTitle)
                    .font(.appFont(22))
                    .dynamicTypeSize(...Metrics.maximumDynamicTypeSize)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .id(topBarTitle)
                    .transition(.opacity.combined(with: .offset(y: -8)))
            }
        }
    }

    private var finishButton: some View {
        AppActionButton(
            title: String(localized: "Finish", comment: "Button that finishes the onboarding keyboard tour."),
            style: .primary,
            size: .compact,
            fontSize: 16,
            isEnabled: tourState.canFinish,
            action: handlePrimaryAction
        )
        .dynamicTypeSize(...Metrics.maximumDynamicTypeSize)
    }

    private var topBarTitle: String? {
        switch tourState.scene {
        case .a:
            return String(localized: "Select KeyVox", comment: "Top bar title on the onboarding keyboard tour page about switching to the KeyVox keyboard. KeyVox is a brand name and stays in English.")
        case .b:
            return String(localized: "Try It Out!", comment: "Top bar title on the onboarding keyboard tour page where the user tries dictation.")
        case .c:
            return String(localized: "Success!", comment: "Top bar title on the last page of the onboarding keyboard tour.")
        }
    }

    /// Each scene keeps its own bottom padding, so a scene's area doesn't change while it slides
    /// out. The dictation and success scenes fill the whole space between the top bar and the
    /// text box.
    private func sceneContent(for geometry: GeometryProxy) -> some View {
        Group {
            switch tourState.scene {
            case .a:
                OnboardingKeyboardTourSceneAView()
                    .padding(.bottom, sceneABottomPadding(for: geometry))
            case .b:
                OnboardingKeyboardTourSceneBView()
                    .padding(.bottom, inputBarClearance(for: geometry))
            case .c:
                OnboardingKeyboardTourSceneCView()
                    .padding(.bottom, inputBarClearance(for: geometry))
            }
        }
        .id(tourState.scene)
        .transition(sceneTransition)
        .animation(.easeInOut(duration: 0.32), value: tourState.scene)
    }

    private var sceneTransition: AnyTransition {
        switch sceneDirection {
        case .forward:
            return .asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            )
        case .backward:
            return .asymmetric(
                insertion: .move(edge: .leading).combined(with: .opacity),
                removal: .move(edge: .trailing).combined(with: .opacity)
            )
        case .none:
            return .opacity
        }
    }

    private var sceneDirection: TourSceneDirection {
        switch (previousScene, tourState.scene) {
        case let (oldScene, newScene) where oldScene == newScene:
            return .none
        case (.a, .b), (.b, .c), (.a, .c):
            return .forward
        case (.c, .b), (.b, .a), (.c, .a):
            return .backward
        default:
            return .none
        }
    }

    private func inputBar(for geometry: GeometryProxy) -> some View {
        AppCard {
            AutoFocusTextField(
                text: $text,
                placeholder: "",
                allowsTextChanges: tourState.hasShownKeyVoxKeyboard,
                onSubmit: {}
            )
            .frame(maxWidth: .infinity)
            .frame(height: 44)
        }
        .overlay {
            if tourState.scene == .a {
                ZStack {
                    OnboardingKeyboardTourSceneAView.GuidanceView()
                        .padding(.horizontal, AppTheme.cardPadding)

                    OnboardingKeyboardTourSceneAView.ArrowView()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 20)
                }
                .allowsHitTesting(false)
            } else if tourState.scene == .b, text.isEmpty {
                // Hidden until the keyboard comes up, then a quick fade in; leaves the moment
                // dictated text lands in the box.
                OnboardingKeyboardTourSceneBView.GuidanceView()
                    .padding(.horizontal, AppTheme.cardPadding)
                    .allowsHitTesting(false)
                    .animation(.easeOut(duration: Metrics.boxGuidanceFadeDuration)) { guidance in
                        guidance.opacity(keyboardObserver.isKeyboardVisible ? 1 : 0)
                    }
            }
        }
        .frame(width: inputBarWidth(for: geometry))
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            inputBarHeight = height
        }
    }

    /// The window's width less the screen padding, kept to the readable content width on iPad.
    private func inputBarWidth(for geometry: GeometryProxy) -> CGFloat {
        let width = max(0, geometry.size.width - (AppTheme.screenPadding * 2))
        return AppDevice.isPad ? min(width, AppTheme.readableContentWidth) : width
    }

    private func keyboardLift(for geometry: GeometryProxy) -> CGFloat {
        guard keyboardObserver.keyboardHeight > 0 else {
            return 0
        }

        return max(0, keyboardObserver.keyboardHeight - geometry.safeAreaInsets.bottom)
    }

    private func sceneABottomPadding(for geometry: GeometryProxy) -> CGFloat {
        inputBarClearance(for: geometry) + Metrics.sceneATextBoxSpacing
    }

    /// The distance from the bottom of the screen to the top of the text box.
    private func inputBarClearance(for geometry: GeometryProxy) -> CGFloat {
        keyboardLift(for: geometry)
            + Metrics.inputBarBottomSpacing
            + inputBarHeight
    }

    private func refreshAfterKeyboardPresentation() {
        keyboardAccessProbe.refresh()
        syncKeyboardPresentationState()

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            keyboardAccessProbe.refresh()
            syncKeyboardPresentationState()
        }
    }

    private func syncKeyboardPresentationState() {
        guard keyboardAccessProbe.hasShownKeyVoxKeyboard else { return }
        tourState.hasShownKeyVoxKeyboard = true
    }

    private func handleLatestTranscription(_ latestTranscription: String?) {
        guard scenePhase == .active,
              tourState.hasShownKeyVoxKeyboard,
              let latestTranscription,
              !latestTranscription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        tourState.hasCompletedFirstTourTranscription = true
    }

    private func handlePrimaryAction() {
        guard tourState.canFinish else { return }

        if tourState.scene == .c {
            appHaptics.medium()
            withAnimation(.easeOut(duration: 0.18)) {
                isInputBarVisible = false
            }

            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil,
                from: nil,
                for: nil
            )

            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                onboardingStore.completeKeyboardTour()
            }
            return
        }

        onboardingStore.completeKeyboardTour()
    }
}
