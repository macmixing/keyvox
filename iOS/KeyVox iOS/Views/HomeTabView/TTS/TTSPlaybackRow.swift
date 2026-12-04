import SwiftUI

/// The row under Speak's title: the playback bar while playback can be scrubbed, and otherwise
/// the status line, with its percentage, or the warning that takes its place. The Speak card and
/// the Speak reader's dock both show it.
struct TTSPlaybackRow: View {
    let ttsManager: TTSManager
    let showsReplayScrubber: Bool
    let showsLiveScrubber: Bool
    let statusText: String
    /// Shown beside the status line; nil for none.
    let percentageText: String?
    let showsStatus: Bool
    /// The warning mounted in the status line's place; nil for none.
    let warningText: String?
    let showsWarning: Bool
    /// Seeks to a fraction of the replay.
    let onReplayScrub: (Double) -> Void
    /// Seeks to a sample of the audio generated so far.
    let onLiveScrub: (Int) -> Void
    /// Centers the status line and the warning instead of leading them, as the reader's dock does.
    var centersStatus = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if showsReplayScrubber {
                TTSReplayProgressScrubber(
                    playbackProgress: ttsManager.playbackProgressModel,
                    ttsManager: ttsManager,
                    onScrub: onReplayScrub
                )
            } else if showsLiveScrubber {
                TTSLiveProgressScrubber(
                    playbackProgress: ttsManager.playbackProgressModel,
                    onScrub: onLiveScrub
                )
            } else {
                ZStack(alignment: centersStatus ? .top : .topLeading) {
                    HStack(alignment: .center, spacing: 12) {
                        Text(statusText)
                            .font(.appFont(14, variant: .light))
                            .foregroundStyle(.white.opacity(0.7))
                            .multilineTextAlignment(centersStatus ? .center : .leading)
                            .frame(maxWidth: .infinity, alignment: centersStatus ? .center : .leading)
                            .opacity(showsStatus ? 1 : 0)

                        if let percentageText {
                            Text(percentageText)
                                .font(.appFont(14, variant: .medium))
                                .foregroundStyle(.yellow)
                                .opacity(showsStatus ? 1 : 0)
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: showsStatus)

                    if let warningText {
                        InlineWarningRow(text: warningText, alignmentMode: centersStatus ? .centered : .leading)
                            .opacity(showsWarning ? 1 : 0)
                            .animation(.easeInOut(duration: 0.2), value: showsWarning)
                    }
                }
                .frame(maxWidth: .infinity, alignment: centersStatus ? .top : .topLeading)
            }
        }
    }
}
