import SwiftUI

/// The Speak mark with its wave following a voice. While the voice is live the wave and the
/// mark's glow follow its level, read once a frame; when the voice stops, however it stops,
/// both ease back to the mark's resting shape. Nothing is read while the voice is not live.
struct SpeakMarkVoiceView: View {
    private enum Motion {
        /// Each reading is eased into, so the wave glides between levels and into its first one.
        static let followAnimation = Animation.linear(duration: 0.08)
        static let restAnimation = Animation.spring(response: 0.6, dampingFraction: 0.86)
        static let restingWaveAmplitude: CGFloat = 1
    }

    let isVoiceLive: Bool
    /// The voice's level, from 0 to 1.
    let voiceLevel: () -> CGFloat

    @State private var waveAmplitude = Motion.restingWaveAmplitude
    @State private var glow: CGFloat = 0

    var body: some View {
        SpeakMarkView(waveAmplitude: waveAmplitude)
            .foregroundStyle(.yellow)
            .shadow(color: .yellow.opacity(0.3 + 0.3 * glow), radius: 10 + 10 * glow)
            .background {
                TimelineView(.animation(paused: isVoiceLive == false)) { timeline in
                    Color.clear
                        .onChange(of: timeline.date) { _, _ in
                            followVoice()
                        }
                }
            }
            .onChange(of: isVoiceLive) { _, isLive in
                guard isLive == false else { return }
                returnToRest()
            }
    }

    /// The wave nearly flattens between words and stands a little taller than the mark's own
    /// wave at the voice's loudest.
    private func followVoice() {
        guard isVoiceLive else { return }
        let level = min(1, max(0, voiceLevel()))
        withAnimation(Motion.followAnimation) {
            waveAmplitude = 0.35 + 0.9 * level
            glow = level
        }
    }

    private func returnToRest() {
        withAnimation(Motion.restAnimation) {
            waveAmplitude = Motion.restingWaveAmplitude
            glow = 0
        }
    }
}
