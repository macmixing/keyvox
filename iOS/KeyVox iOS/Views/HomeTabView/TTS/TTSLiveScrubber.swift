import SwiftUI

/// The bar that seeks live playback while the synthesis is still generating. A drag reaches back
/// anywhere in the audio generated so far and forward only as far as the timeline's seekable end.
struct TTSLiveScrubber: View {
    let timeline: TTSLiveSeekTimeline
    let onScrub: (Int) -> Void

    @State private var scrubSampleCount: Int?

    private var thumbSampleCount: Int {
        scrubSampleCount ?? timeline.playedSampleCount
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                TTSLiveScrubberTrack(
                    totalSampleCount: Double(timeline.totalSampleCount),
                    thumbSampleCount: Double(thumbSampleCount),
                    generatedSampleCount: Double(timeline.generatedSampleCount)
                )
                .animation(.easeOut(duration: 0.25), value: timeline.totalSampleCount)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            scrubSampleCount = clampedSampleCount(atX: value.location.x, width: geometry.size.width)
                        }
                        .onEnded { value in
                            let sampleCount = clampedSampleCount(atX: value.location.x, width: geometry.size.width)
                            scrubSampleCount = nil
                            onScrub(sampleCount)
                        }
                )
            }
            .frame(height: TTSLiveScrubberTrack.thumbDiameter)
            .accessibilityRepresentation {
                Slider(value: accessibilityFraction, in: 0...1)
            }

            TTSPlaybackTimeLabels(
                currentTimeSeconds: Double(thumbSampleCount) / timeline.sampleRate,
                durationSeconds: Double(timeline.totalSampleCount) / timeline.sampleRate
            )
        }
    }

    private var accessibilityFraction: Binding<Double> {
        Binding(
            get: {
                guard timeline.totalSampleCount > 0 else { return 0 }
                return Double(timeline.playedSampleCount) / Double(timeline.totalSampleCount)
            },
            set: { fraction in
                onScrub(clampedSampleCount(forFraction: fraction))
            }
        )
    }

    private func clampedSampleCount(atX x: CGFloat, width: CGFloat) -> Int {
        clampedSampleCount(forFraction: TTSLiveScrubberTrack.fraction(atX: x, width: width))
    }

    private func clampedSampleCount(forFraction fraction: Double) -> Int {
        let sampleCount = Int(Double(timeline.totalSampleCount) * fraction)
        return min(max(0, sampleCount), timeline.seekableEndSampleCount)
    }
}
