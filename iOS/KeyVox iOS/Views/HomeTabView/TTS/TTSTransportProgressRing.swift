import SwiftUI

/// The transport button's playback progress ring, which redraws as playback moves without
/// redrawing the rest of Home.
struct TTSTransportProgressRing: View {
    @ObservedObject var playbackProgress: TTSPlaybackProgress
    let isVisible: Bool

    var body: some View {
        Circle()
            .trim(from: 0, to: CGFloat(min(1, max(0, playbackProgress.value))))
            .stroke(
                Color.indigo,
                style: StrokeStyle(lineWidth: 4, lineCap: .butt)
            )
            .rotationEffect(.degrees(-90))
            .padding(2)
            .opacity(isVisible ? 1 : 0)
    }
}
