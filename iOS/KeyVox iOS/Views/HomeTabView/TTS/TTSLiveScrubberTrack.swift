import SwiftUI

/// The live playback bar's track: the audio played, the lighter audio generated so far, and the
/// thumb, all laid out against a total that eases to its new length when the estimate changes.
struct TTSLiveScrubberTrack: View, Animatable {
    static let thumbDiameter: CGFloat = 28
    static let trackHeight: CGFloat = 4

    var totalSampleCount: Double
    let thumbSampleCount: Double
    let generatedSampleCount: Double

    var animatableData: Double {
        get { totalSampleCount }
        set { totalSampleCount = newValue }
    }

    var body: some View {
        GeometryReader { geometry in
            let thumbX = Self.thumbCenterX(for: thumbSampleCount, totalSampleCount: totalSampleCount, width: geometry.size.width)
            let generatedX = Self.thumbCenterX(for: generatedSampleCount, totalSampleCount: totalSampleCount, width: geometry.size.width)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color(uiColor: .systemFill))
                    .frame(height: Self.trackHeight)

                Capsule()
                    .fill(Color.yellow.opacity(0.35))
                    .frame(width: max(0, generatedX), height: Self.trackHeight)

                Capsule()
                    .fill(Color.yellow)
                    .frame(width: max(0, thumbX), height: Self.trackHeight)

                Circle()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .frame(width: Self.thumbDiameter, height: Self.thumbDiameter)
                    .offset(x: thumbX - Self.thumbDiameter / 2)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: Self.thumbDiameter)
    }

    /// Where a sample sits on the track; the thumb's center stays inside the track's ends.
    static func thumbCenterX(for sampleCount: Double, totalSampleCount: Double, width: CGFloat) -> CGFloat {
        let fraction = totalSampleCount > 0 ? min(max(0, sampleCount / totalSampleCount), 1) : 0
        let radius = thumbDiameter / 2
        return radius + CGFloat(fraction) * max(0, width - thumbDiameter)
    }

    /// The fraction of the total at a point on the track.
    static func fraction(atX x: CGFloat, width: CGFloat) -> Double {
        let usableWidth = width - thumbDiameter
        guard usableWidth > 0 else { return 0 }
        return min(max(0, Double((x - thumbDiameter / 2) / usableWidth)), 1)
    }
}
