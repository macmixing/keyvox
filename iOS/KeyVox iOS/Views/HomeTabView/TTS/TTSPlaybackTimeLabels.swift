import SwiftUI

/// The elapsed and total times under a Speak playback bar.
struct TTSPlaybackTimeLabels: View {
    let currentTimeSeconds: Double
    let durationSeconds: Double

    var body: some View {
        HStack(spacing: 12) {
            Text(Self.formattedTime(currentTimeSeconds))
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(Self.formattedTime(durationSeconds))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.appFont(13, variant: .medium))
        .foregroundStyle(.yellow.opacity(0.95))
        .monospacedDigit()
    }

    private static func formattedTime(_ seconds: Double) -> String {
        let clampedSeconds = max(0, Int(seconds.rounded(.down)))
        let minutes = clampedSeconds / 60
        let remainingSeconds = clampedSeconds % 60
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }
}
