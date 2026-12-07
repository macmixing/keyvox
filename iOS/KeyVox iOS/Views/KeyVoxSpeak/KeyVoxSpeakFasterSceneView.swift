import Foundation
import SwiftUI

struct KeyVoxSpeakFasterSceneView: View {
    let isVisible: Bool

    @State private var heroOpacity: Double = 0
    @State private var heroScale: CGFloat = 0.7
    @State private var badgeOpacity: Double = 0
    @State private var badgeScale: CGFloat = 0.4
    @State private var titleOpacity: Double = 0
    @State private var bodyOpacity: Double = 0
    @State private var pulseScale: CGFloat = 1.0
    @State private var animationTask: Task<Void, Never>?
    @State private var hasAnimated = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)

                    hero
                        .padding(.bottom, 32)

                    Text("Speak Is Way Faster", comment: "Title of the KeyVox Speak page telling people who already use Speak that it now starts much faster. Speak is the KeyVox Speak brand name and stays in English.")
                        .font(.appFont(35, variant: .medium))
                        .keyVoxSpeakPageTitleTextSize()
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                        .opacity(titleOpacity)
                        .padding(.bottom, 4)

                    Text("And it works anywhere.", comment: "Line under the title “Speak Is Way Faster” on the KeyVox Speak page for people who already use Speak. It completes the title's sentence and introduces the pages after it, which set up a shortcut that reads copied text aloud from any app.")
                        .font(.appFont(22, variant: .medium))
                        .foregroundStyle(.yellow)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                        .opacity(titleOpacity)
                        .padding(.bottom, 10)

                    Text("Speak now starts talking in seconds, even on long text, and keeps going wherever you are.\n\nChoose from \(voiceCountText) and preview them in Settings under KeyVox Speak.", comment: "Body of the KeyVox Speak page telling people who already use Speak that it now starts much faster, keeps playing after they leave the app, and offers more voices. The placeholder is the number of voices KeyVox Speak offers, such as “16 voices”, shown in a heavier font. Settings is the KeyVox app's Settings tab, and KeyVox Speak is the name of its row there. Speak and KeyVox Speak are brand names and stay in English.")
                        .font(.appFont(18, variant: .light))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(bodyOpacity)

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

    private var voiceCountText: Text {
        Text("\(AppSettingsStore.TTSVoice.userFacingCases.count) voices", comment: "Number of voices KeyVox Speak offers, shown in a heavier font inside the sentence “Choose from %@ and preview them in Settings under KeyVox Speak.” on the KeyVox Speak page for people who already use Speak.")
            .font(.appFont(18, variant: .medium))
    }

    private var hero: some View {
        Image("keyvox-speak")
            .resizable()
            .scaledToFit()
            .frame(width: 96, height: 96)
            .shadow(color: .yellow.opacity(0.3), radius: 10)
            .overlay(alignment: .bottomTrailing) {
                ZStack {
                    Circle()
                        .fill(AppTheme.accent)
                        .frame(width: 40, height: 40)

                    Image(systemName: "bolt.fill")
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(.yellow)
                }
                .scaleEffect(pulseScale)
                .shadow(color: .yellow.opacity(0.35), radius: 8)
                .opacity(badgeOpacity)
                .scaleEffect(badgeScale)
                .offset(x: 10, y: 8)
            }
            .opacity(heroOpacity)
            .scaleEffect(heroScale)
            .accessibilityHidden(true)
    }

    private func startEntranceIfNeeded() {
        guard !hasAnimated else { return }
        hasAnimated = true

        stopEntrance()
        heroOpacity = 0
        heroScale = 0.7
        badgeOpacity = 0
        badgeScale = 0.4
        titleOpacity = 0
        bodyOpacity = 0

        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                heroOpacity = 1
                heroScale = 1.0
            }

            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                badgeOpacity = 1
                badgeScale = 1.0
            }

            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                titleOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.15))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                bodyOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }

            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                pulseScale = 1.08
            }
        }
    }

    private func stopEntrance() {
        animationTask?.cancel()
        animationTask = nil
    }
}
