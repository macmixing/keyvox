import SwiftUI

/// The small ring on a KeyVox Speak voice's row that fills as the voice downloads.
struct SpeakVoiceDownloadRing: View {
    /// How much of the ring is filled, from 0 to 1.
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.18), lineWidth: 2.5)

            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(.yellow, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: progress)
        }
        .frame(width: 22, height: 22)
        .frame(width: 32, height: 32)
    }
}
