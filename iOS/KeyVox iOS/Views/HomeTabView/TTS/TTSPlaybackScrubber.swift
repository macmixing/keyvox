import SwiftUI

/// Speak's one playback bar, for live and replay playback alike. Only a drag that starts on the
/// thumb seeks, and the thumb follows the finger from where it was; a tap, or a drag that starts
/// anywhere else on the bar, leaves playback where it is. A drag reaches back anywhere in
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
    /// The drag in progress: one that grabbed the thumb, or one that started elsewhere and is ignored.
    @State private var drag: Drag?

    private enum Drag: Equatable {
        case thumb(startSeconds: Double, startX: CGFloat)
        case ignored
    }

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
                    DragGesture()
                        .onChanged { value in
                            if drag == nil {
                                drag = beginDrag(atX: value.startLocation.x, width: geometry.size.width)
                            }
                            guard case let .thumb(_, startX) = drag else { return }
                            isSettling = false
                            scrubSeconds = clampedSeconds(atX: startX + value.translation.width, width: geometry.size.width)
                        }
                        .onEnded { value in
                            defer { drag = nil }
                            guard case let .thumb(startSeconds, startX) = drag else { return }
                            release(
                                at: clampedSeconds(atX: startX + value.translation.width, width: geometry.size.width),
                                from: startSeconds
                            )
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

    /// Grabs the thumb when the drag starts on it, and ignores the drag otherwise.
    private func beginDrag(atX x: CGFloat, width: CGFloat) -> Drag {
        let thumbX = TTSScrubberTrack.thumbCenterX(for: thumbSeconds, total: position.totalSeconds, width: width)
        guard abs(x - thumbX) <= TTSScrubberTrack.thumbDiameter / 2 else { return .ignored }
        return .thumb(startSeconds: thumbSeconds, startX: thumbX)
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
