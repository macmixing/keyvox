import Foundation
import SwiftUI

struct KeyVoxSpeakSceneAView: View {
    private static let demoResourceName = "keyvox-speak-demo"
    private static let featuredVoice = AppSettingsStore.TTSVoice.alba

    @EnvironmentObject private var ttsPreviewPlayer: TTSPreviewPlayer

    let isVisible: Bool

    @State private var logoOpacity: Double = 0
    @State private var logoScale: CGFloat = 0.7
    @State private var titleOpacity: Double = 0
    @State private var subtitleOpacity: Double = 0
    @State private var demoCardOpacity: Double = 0
    @State private var demoCardOffset: CGFloat = 18
    @State private var localAITextOpacity: Double = 0
    @State private var pulseScale: CGFloat = 1.0
    @State private var animationTask: Task<Void, Never>?
    @State private var hasAnimated = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)

                    LogoBarView(size: 80)
                        .opacity(logoOpacity)
                        .scaleEffect(logoScale)
                        .padding(.bottom, 28)

                    Text(verbatim: "KeyVox Speak")
                        .font(.appFont(35, variant: .medium))
                        .keyVoxSpeakPageTitleTextSize()
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(titleOpacity)
                        .padding(.bottom, 6)

                    Text("Copy text. Hear it speak.", comment: "Tagline on the KeyVox Speak intro page.")
                        .font(.appFont(20, variant: .light))
                        .foregroundStyle(.white.opacity(0.78))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(subtitleOpacity)
                        .padding(.bottom, 23)

                    keyVoxSpeakDemoCard
                        .opacity(demoCardOpacity)
                        .offset(y: demoCardOffset)
                        .padding(.bottom, 23)

                    Text("Up to \(AppSettingsStore.TTSVoice.userFacingCases.count) on-device AI voices", comment: "Feature note on the KeyVox Speak intro page. The placeholder is the number of voices KeyVox Speak offers.")
                        .font(.appFont(18, variant: .light))
                        .foregroundStyle(.white.opacity(0.78))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(localAITextOpacity)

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

    private var keyVoxSpeakDemoCard: some View {
        let isActive = ttsPreviewPlayer.isActive(resourceName: Self.demoResourceName)
        let isPlaying = isActive && ttsPreviewPlayer.isPlaying
        let symbolName = isPlaying ? "pause.circle.fill" : "play.circle.fill"
        let canPlayPreview = ttsPreviewPlayer.hasPreview(resourceName: Self.demoResourceName)

        return Button {
            ttsPreviewPlayer.togglePlayback(resourceName: Self.demoResourceName)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbolName)
                    .font(.system(size: 42, weight: .regular))
                    .foregroundStyle(canPlayPreview ? .yellow : .white.opacity(0.28))
                    .scaleEffect(pulseScale)
                    .shadow(color: .yellow.opacity(isPlaying ? 0.5 : 0.25), radius: isPlaying ? 12 : 6)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Listen to this first", comment: "Title of the demo playback card on the KeyVox Speak intro page.")
                        .font(.appFont(18, variant: .medium))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Tap play to hear \(Self.featuredVoice.displayName)'s voice.", comment: "Description on the demo playback card on the KeyVox Speak intro page. The placeholder is the voice name, which stays in English.")
                        .font(.appFont(15, variant: .light))
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                waveformIndicator
                    .opacity(isPlaying ? 1 : 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                    .fill(Color.white.opacity(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                            .stroke(isPlaying ? Color.yellow.opacity(0.35) : Color.white.opacity(0.12), lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(NoOpacityButtonStyle())
        .disabled(!canPlayPreview)
        .animation(.easeInOut(duration: 0.3), value: isPlaying)
        .accessibilityLabel(isPlaying ? String(localized: "Pause KeyVox Speak demo", comment: "VoiceOver label for the demo playback button on the KeyVox Speak intro page while it plays. KeyVox Speak is a brand name and stays in English.") : String(localized: "Play KeyVox Speak demo", comment: "VoiceOver label for the demo playback button on the KeyVox Speak intro page. KeyVox Speak is a brand name and stays in English."))
    }
    
    private struct NoOpacityButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
        }
    }

    private var waveformIndicator: some View {
            Image(systemName: "speaker.wave.2.fill")
            .resizable()
            .scaledToFit()
            .frame(height: 20)
            .foregroundStyle(.yellow)
    }

    private func startEntranceIfNeeded() {
        guard !hasAnimated else { return }
        hasAnimated = true

        stopEntrance()
        logoOpacity = 0
        logoScale = 0.7
        titleOpacity = 0
        subtitleOpacity = 0
        demoCardOpacity = 0
        demoCardOffset = 18
        localAITextOpacity = 0

        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                logoOpacity = 1
                logoScale = 1.0
            }

            try? await Task.sleep(for: .seconds(0.35))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                titleOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.15))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                subtitleOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.25))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                demoCardOpacity = 1
                demoCardOffset = 0
            }

            try? await Task.sleep(for: .seconds(0.25))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.35)) {
                localAITextOpacity = 1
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
