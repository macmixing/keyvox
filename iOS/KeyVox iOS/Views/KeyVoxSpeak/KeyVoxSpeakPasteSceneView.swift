import Foundation
import SwiftUI

struct KeyVoxSpeakPasteSceneView: View {
    private enum Video {
        static let name = "PasteFromOtherApps"
        static let aspectRatio: CGFloat = 1024.0 / 610.0
        static let maxWidth: CGFloat = 350
    }

    let isVisible: Bool

    @State private var isVideoReady = false
    @State private var headerOpacity: Double = 0
    @State private var videoOpacity: Double = 0
    @State private var videoOffset: CGFloat = 18
    @State private var animationTask: Task<Void, Never>?
    @State private var hasAnimated = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 20)

                    VStack(spacing: 6) {
                        Text("Skip the Paste Prompt", comment: "Title of the KeyVox Speak page that shows how to allow pasting from other apps in Settings, so iOS stops asking for permission each time Speak reads copied text.")
                            .font(.appFont(35, variant: .medium))
                            .keyVoxSpeakPageTitleTextSize()
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.center)

                        Text("Set “Paste from Other Apps” to “Allow” in KeyVox’s settings, and Speak reads what you copy without asking every time.", comment: "Body of the KeyVox Speak page that shows how to allow pasting from other apps. Use Apple's official names for Paste from Other Apps and Allow in this language. KeyVox and Speak are brand names and stay in English.")
                            .font(.appFont(18, variant: .light))
                            .foregroundStyle(.white.opacity(0.7))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .opacity(headerOpacity)
                    .padding(.bottom, 24)

                    VStack(spacing: 12) {
                        video

                        if SetupVideoCaption.isShown {
                            SetupVideoCaptionView(
                                text: String(localized: "In “Paste from Other Apps,” choose “Allow.”", comment: "Caption under the KeyVox Speak video that shows the Paste from Other Apps setting, shown in place of the video's English words. Use Apple's official names for Paste from Other Apps and Allow in this language.")
                            )
                        }
                    }
                    .opacity(videoOpacity)
                    .offset(y: videoOffset)

                    Spacer(minLength: 48)
                }
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
        .onChange(of: isVisible, initial: true) { _, visible in
            guard visible else { return }
            startEntranceIfNeeded()
        }
    }

    private var video: some View {
        LoopingVideoPlayer(
            videoName: Video.name,
            isPlaying: isVisible,
            isReady: $isVideoReady
        )
        .aspectRatio(Video.aspectRatio, contentMode: .fit)
        .background {
            if isVideoReady == false {
                videoPlaceholder
            }
        }
        .frame(maxWidth: Video.maxWidth)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var videoPlaceholder: some View {
        RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
            .fill(Color.white.opacity(0.07))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
            .overlay {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(.yellow.opacity(0.6))
            }
    }

    private func startEntranceIfNeeded() {
        guard !hasAnimated else { return }
        hasAnimated = true

        stopEntrance()
        headerOpacity = 0
        videoOpacity = 0
        videoOffset = 18

        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.15))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                headerOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.18))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
                videoOpacity = 1
                videoOffset = 0
            }
        }
    }

    private func stopEntrance() {
        animationTask?.cancel()
        animationTask = nil
    }
}
