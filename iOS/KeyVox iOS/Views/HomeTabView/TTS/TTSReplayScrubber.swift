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
            Slider(
                value: Binding(
                    get: { scrubProgress },
                    set: { scrubProgress = $0 }
                ),
                in: 0...1,
                onEditingChanged: handleEditingChanged
            )
            .tint(.yellow)
            .animation(.linear(duration: 1.0 / 30.0), value: scrubProgress)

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

    private func handleEditingChanged(_ editing: Bool) {
        isScrubbing = editing
        if editing == false {
            onScrub(scrubProgress)
        }
    }
}
