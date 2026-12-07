import SwiftUI

/// Speak's one playback bar, for live and replay playback alike. Only a drag that starts on the
/// thumb seeks, and the thumb follows the finger from where it was; a tap, or a drag that starts
/// anywhere else on the bar, leaves playback where it is and goes to what is behind the bar. A drag
/// reaches back anywhere in the audio generated so far and forward only to the seekable end, and a
/// released drag holds the thumb where it was dropped until playback reports reaching it. A scrub
/// released at a new position gives one light haptic.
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
    /// The drag in progress: one that grabbed the thumb at touch-down, or one that started elsewhere
    /// and is ignored. A finished drag clears it, and a cancelled one is cleared when the touch goes.
    @State private var drag: Drag?
    /// Whether a touch is on the bar; it resets whether the drag ends or is cancelled.
    @GestureState private var isTouchingBar = false

    private enum Drag: Equatable {
        /// Seeks only once the finger has moved the scrub start distance.
        case thumb(startSeconds: Double, startX: CGFloat, hasMoved: Bool)
        case ignored
    }

    /// How far the finger moves before a grabbed thumb starts scrubbing, as for a drag gesture.
    private static let scrubStartDistance: CGFloat = 10

    @Environment(\.appHaptics) private var appHaptics

    private var thumbSeconds: Double {
        scrubSeconds ?? position.playedSeconds
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                let thumbDiameter = TTSScrubberTrack.thumbDiameter
                let thumbX = TTSScrubberTrack.thumbCenterX(
                    for: thumbSeconds,
                    total: position.totalSeconds,
                    width: geometry.size.width
                )

                TTSScrubberTrack(
                    total: position.totalSeconds,
                    played: thumbSeconds,
                    generated: position.generatedSeconds
                )
                .animation(.easeOut(duration: 0.25), value: position.totalSeconds)
                // Only the thumb takes touches, so a touch anywhere else on the bar goes to what is
                // behind it, such as the Home page's scroll.
                .contentShape(
                    Rectangle()
                        .size(width: thumbDiameter, height: thumbDiameter)
                        .offset(x: thumbX - thumbDiameter / 2)
                )
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($isTouchingBar) { _, isTouching, _ in
                            isTouching = true
                        }
                        .onChanged { value in
                            if drag == nil {
                                drag = beginDrag(atX: value.startLocation.x, width: geometry.size.width)
                            }
                            guard case let .thumb(startSeconds, startX, hasMoved) = drag else { return }
                            if !hasMoved {
                                let distance = hypot(value.translation.width, value.translation.height)
                                guard distance >= Self.scrubStartDistance else { return }
                                drag = .thumb(startSeconds: startSeconds, startX: startX, hasMoved: true)
                            }
                            isSettling = false
                            scrubSeconds = clampedSeconds(atX: startX + value.translation.width, width: geometry.size.width)
                        }
                        .onEnded { value in
                            defer { drag = nil }
                            guard case let .thumb(startSeconds, startX, true) = drag else { return }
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
        .onChange(of: isTouchingBar) { _, isTouching in
            // A drag still held once the touch has gone was cancelled: it drops its unreleased
            // preview and seeks nothing.
            guard !isTouching, let cancelledDrag = drag else { return }
            drag = nil
            if case .thumb(_, _, true) = cancelledDrag {
                scrubSeconds = nil
            }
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

    /// Grabs the thumb when the touch lands on it, and ignores the drag otherwise.
    private func beginDrag(atX x: CGFloat, width: CGFloat) -> Drag {
        let thumbX = TTSScrubberTrack.thumbCenterX(for: thumbSeconds, total: position.totalSeconds, width: width)
        guard abs(x - thumbX) <= TTSScrubberTrack.thumbDiameter / 2 else { return .ignored }
        return .thumb(startSeconds: thumbSeconds, startX: thumbX, hasMoved: false)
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
