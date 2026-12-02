import SwiftUI

struct TTSReplayScrubber: View {
    let progress: Double
    let currentTimeSeconds: Double
    let durationSeconds: Double
    let onScrub: (Double) -> Void

    @State private var scrubProgress: Double
    @State private var isScrubbing = false

    init(
        progress: Double,
        currentTimeSeconds: Double,
        durationSeconds: Double,
        onScrub: @escaping (Double) -> Void
    ) {
        self.progress = progress
        self.currentTimeSeconds = currentTimeSeconds
        self.durationSeconds = durationSeconds
        self.onScrub = onScrub
        _scrubProgress = State(initialValue: progress)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // The same bar as live playback; replay audio is all generated, so its lighter
            // fill spans the whole track.
            GeometryReader { geometry in
                TTSScrubberTrack(
                    totalSampleCount: 1,
                    thumbSampleCount: scrubProgress,
                    generatedSampleCount: 1
                )
                .animation(.linear(duration: 1.0 / 30.0), value: scrubProgress)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isScrubbing = true
                            scrubProgress = TTSScrubberTrack.fraction(atX: value.location.x, width: geometry.size.width)
                        }
                        .onEnded { value in
                            scrubProgress = TTSScrubberTrack.fraction(atX: value.location.x, width: geometry.size.width)
                            isScrubbing = false
                            onScrub(scrubProgress)
                        }
                )
            }
            .frame(height: TTSScrubberTrack.thumbDiameter)
            .accessibilityRepresentation {
                Slider(
                    value: Binding(
                        get: { scrubProgress },
                        set: { fraction in
                            scrubProgress = fraction
                            onScrub(fraction)
                        }
                    ),
                    in: 0...1
                )
            }

            TTSPlaybackTimeLabels(
                currentTimeSeconds: isScrubbing ? durationSeconds * scrubProgress : currentTimeSeconds,
                durationSeconds: durationSeconds
            )
        }
        .onChange(of: progress, initial: true) { _, newValue in
            guard isScrubbing == false else { return }
            scrubProgress = newValue
        }
    }
}
