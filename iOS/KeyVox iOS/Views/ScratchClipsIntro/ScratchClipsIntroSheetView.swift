import SwiftUI

/// The Scratch and Clips introduction: one page (`ScratchClipsIntroSceneView`) over two actions
/// that stay at the bottom, Open Scratch and, while Clips is off the keyboard toolbar, Add Clips
/// to Your Keyboard, which pushes the Toolbar screen onto the sheet's own stack to put Clips
/// there. Close, in the upper corner, is the only way to put the sheet away without opening
/// Scratch.
struct ScratchClipsIntroSheetView: View {
    @EnvironmentObject private var introController: ScratchClipsIntroController
    @EnvironmentObject private var settingsStore: AppSettingsStore
    @Environment(\.appHaptics) private var appHaptics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isToolbarSetupShown = false
    @State private var pageOpacity: Double = 0
    @State private var actionsOpacity: Double = 0
    @State private var entranceTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.screenBackground
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    ScratchClipsIntroSceneView()
                        .opacity(pageOpacity)

                    actions
                        .appSheetBottomPadding(20)
                        .opacity(actionsOpacity)
                }

                VStack {
                    HStack {
                        Spacer()

                        Button(action: close) {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.58))
                                .frame(width: 36, height: 36)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(PageCopy.close)
                        .buttonStyle(.plain)
                        .padding(.top, 7)
                        .padding(.trailing, 7)
                    }

                    Spacer()
                }
            }
            .navigationTitle("")
            .navigationDestination(isPresented: $isToolbarSetupShown) {
                KeyboardToolbarScreen(guiding: .clips)
            }
        }
        .interactiveDismissDisabled()
        .onAppear(perform: startEntrance)
        .onDisappear {
            entranceTask?.cancel()
            entranceTask = nil
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            AppActionButton(
                title: ScratchClipsIntroCopy.openScratch,
                style: .primary,
                fillsWidth: true,
                size: .compact,
                fontSize: 22,
                action: openScratch
            )

            if settingsStore.keyboardToolbarLayout.contains(.clips) == false {
                AddClipsToKeyboardButton(fontSize: 17) {
                    appHaptics.light()
                    isToolbarSetupShown = true
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .background(AppTheme.screenBackground)
    }

    private func openScratch() {
        appHaptics.light()
        introController.openScratch()
    }

    private func close() {
        appHaptics.light()
        introController.close()
    }

    /// The page fades in, then the actions under it, as the KeyVox Vibes introduction's do.
    private func startEntrance() {
        guard entranceTask == nil else { return }
        guard reduceMotion == false else {
            pageOpacity = 1
            actionsOpacity = 1
            return
        }

        entranceTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.easeIn(duration: 0.4)) {
                pageOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }

            withAnimation(.easeIn(duration: 0.4)) {
                actionsOpacity = 1
            }
        }
    }
}
