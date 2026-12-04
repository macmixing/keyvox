import SwiftUI

/// Speak's one playback bar, for live and replay playback alike. A drag reaches back anywhere in
/// the audio generated so far and forward only to the seekable end, and a released drag holds the
/// thumb where it was dropped until playback reports reaching it. A scrub released at a new
/// position gives one light haptic.
struct TTSPlaybackScrubber: View {
    /// Where playback stands, in seconds. Replay has all its audio generated and reachable.
    struct Position: Equatable {
        let playedSeconds: Double
        let generatedSeconds: Double
        let seekableEndSeconds: Double
        let totalSeconds: Double
    }

    let position: Position
    /// Seeks to a time in seconds, already held within the seekable end.
    let onScrub: (Double) -> Void

    /// The dragged time, held after release until playback reports reaching it.
    @State private var scrubSeconds: Double?
    @State private var isSettling = false
    /// Where the thumb was when the drag in progress began.
    @State private var dragStartSeconds: Double?

    @Environment(\.appHaptics) private var appHaptics

    private var thumbSeconds: Double {
        scrubSeconds ?? position.playedSeconds
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                TTSScrubberTrack(
                    total: position.totalSeconds,
                    played: thumbSeconds,
                    generated: position.generatedSeconds
                )
                .animation(.easeOut(duration: 0.25), value: position.totalSeconds)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if dragStartSeconds == nil {
                                dragStartSeconds = thumbSeconds
                            }
                            isSettling = false
                            scrubSeconds = clampedSeconds(atX: value.location.x, width: geometry.size.width)
                        }
                        .onEnded { value in
                            release(
                                at: clampedSeconds(atX: value.location.x, width: geometry.size.width),
                                from: dragStartSeconds ?? thumbSeconds
                            )
                            dragStartSeconds = nil
                        }
                )
            }
            .frame(height: TTSScrubberTrack.thumbDiameter)
            .accessibilityRepresentation {
                Slider(value: accessibilityFraction, in: 0...1)
            }

            TTSPlaybackTimeLabels(
                currentTimeSeconds: thumbSeconds,
                durationSeconds: position.totalSeconds
            )
        }
        .onChange(of: position.playedSeconds) { _, playedSeconds in
            guard isSettling, let scrubSeconds else { return }
            guard TTSScrubSettling.hasSettled(reportedSeconds: playedSeconds, targetSeconds: scrubSeconds) else { return }
            isSettling = false
            self.scrubSeconds = nil
        }
    }

    private var accessibilityFraction: Binding<Double> {
        Binding(
            get: {
                guard position.totalSeconds > 0 else { return 0 }
                return position.playedSeconds / position.totalSeconds
            },
            set: { fraction in
                release(at: clampedSeconds(forFraction: fraction), from: thumbSeconds)
            }
        )
    }

    /// Commits a scrub that began with the thumb at `startSeconds`.
    private func release(at seconds: Double, from startSeconds: Double) {
        scrubSeconds = seconds
        isSettling = true
        onScrub(seconds)

        if TTSScrubSettling.isNewPosition(releasedSeconds: seconds, startSeconds: startSeconds) {
            appHaptics.light()
        }
    }

    private func clampedSeconds(atX x: CGFloat, width: CGFloat) -> Double {
        clampedSeconds(forFraction: TTSScrubberTrack.fraction(atX: x, width: width))
    }

    private func clampedSeconds(forFraction fraction: Double) -> Double {
        min(max(0, position.totalSeconds * fraction), position.seekableEndSeconds)
    }
}
