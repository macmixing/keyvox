import SwiftUI

extension HomeTabView {
    private enum TTSTranscriptLayout {
        static let cardAnimationDuration = 0.14
        static let revealDelayNanoseconds: UInt64 = 100_000_000
        static let collapseContentDuration = 0.20
    }

    var ttsTranscriptToggleButton: some View {
        Button {
            setTTSTranscriptExpanded(!isTTSTranscriptExpanded)
        } label: {
            ZStack {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.yellow)
                    .opacity(isTTSTranscriptExpanded ? 0 : 1)

                Image(systemName: "text.alignleft")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
                    .opacity(isTTSTranscriptExpanded ? 1 : 0)
            }
            .frame(width: 24, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.22), value: isTTSTranscriptExpanded)
    }

    var ttsTranscriptPanel: some View {
        AppTranscriptBox(
            text: currentPlaybackTranscriptText,
            onFullScreen: { isTTSReaderPresented = true },
            onClose: { setTTSTranscriptExpanded(false) }
        )
        .transition(.identity)
        .id(currentPlaybackTranscriptScrollID)
        .opacity(isTTSTranscriptPanelContentVisible ? 1 : 0)
        .compositingGroup()
        .padding(.top, 2)
        .clipped()
    }

    var showsTTSTranscriptToggle: Bool {
        (ttsManager.isActive || ttsManager.state == .preparing || ttsManager.state == .generating)
            && currentPlaybackTranscriptText.isEmpty == false
    }

    var showsExpandedTTSTranscript: Bool {
        showsTTSTranscriptPanelContainer && !currentPlaybackTranscriptText.isEmpty
    }

    var shouldShowExpandedTTSTranscriptPanel: Bool {
        isTTSTranscriptExpanded
            && currentPlaybackTranscriptText.isEmpty == false
            && (
                isTTSPreparationPresentationActive == false
                || showsTTSPreparationProgress
                || showsTTSTranscriptPanelContainer
                || isTTSTranscriptPanelContentVisible
            )
    }

    var currentPlaybackTranscriptText: String {
        ttsManager.currentPlaybackDisplayText ?? ""
    }

    var currentPlaybackTranscriptScrollID: UUID? {
        ttsManager.activeRequest?.id ?? ttsManager.lastReplayableRequest?.id
    }

    func setTTSTranscriptExpanded(_ isExpanded: Bool) {
        guard isTTSTranscriptExpanded != isExpanded else { return }
        isTTSTranscriptExpanded = isExpanded
    }

    func syncTTSTranscriptPresentation() {
        ttsTranscriptRevealTask?.cancel()
        ttsTranscriptCollapseTask?.cancel()
        showsTTSTranscriptPanelContainer = shouldShowExpandedTTSTranscriptPanel
        isTTSTranscriptPanelContentVisible = shouldShowExpandedTTSTranscriptPanel
    }

    func updateTTSTranscriptPresentation() {
        ttsTranscriptRevealTask?.cancel()
        ttsTranscriptCollapseTask?.cancel()

        if shouldShowExpandedTTSTranscriptPanel {
            if showsTTSTranscriptPanelContainer == false {
                isTTSTranscriptPanelContentVisible = false
                withAnimation(.easeInOut(duration: TTSTranscriptLayout.cardAnimationDuration)) {
                    showsTTSTranscriptPanelContainer = true
                }
            }

            ttsTranscriptRevealTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: TTSTranscriptLayout.revealDelayNanoseconds)
                guard Task.isCancelled == false else { return }

                withAnimation(.easeInOut(duration: TTSTranscriptLayout.cardAnimationDuration)) {
                    isTTSTranscriptPanelContentVisible = true
                }
            }
            return
        }

        withAnimation(.easeInOut(duration: TTSTranscriptLayout.collapseContentDuration)) {
            isTTSTranscriptPanelContentVisible = false
        }

        ttsTranscriptCollapseTask = Task { @MainActor in
            try? await Task.sleep(
                nanoseconds: UInt64(TTSTranscriptLayout.cardAnimationDuration * 1_000_000_000)
            )
            guard Task.isCancelled == false else { return }

            withAnimation(.easeInOut(duration: TTSTranscriptLayout.cardAnimationDuration)) {
                showsTTSTranscriptPanelContainer = false
            }
        }
    }
}
