import Combine
import Foundation

/// How far live or replayed playback has got, kept apart from `TTSManager`'s other published
/// state so only the views that show it redraw as it moves, many times a second.
final class TTSPlaybackProgress: ObservableObject {
    /// From 0 at the start to 1 at the end.
    @Published var value: Double = 0
    /// Where live playback stands within the audio generated so far, while it can seek.
    @Published var liveSeekTimeline: TTSLiveSeekTimeline?
}
