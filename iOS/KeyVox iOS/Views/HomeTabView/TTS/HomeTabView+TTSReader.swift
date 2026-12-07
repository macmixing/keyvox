import SwiftUI

extension HomeTabView {
    /// The full-screen reader for the Speak transcript, with the Speak card's own transport
    /// button, playback row, and preparation progress in its dock.
    var ttsReader: some View {
        SpeakReaderView(
            text: currentPlaybackTranscriptText,
            scrollID: currentPlaybackTranscriptScrollID,
            onClose: { isTTSReaderPresented = false }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 14) {
                    if showsTTSTransportButton {
                        ttsTransportButton
                    }

                    ttsPlaybackRow(centersStatus: true)
                }

                ttsPreparationProgressSlot
            }
            .animation(.easeOut(duration: 0.14), value: isTTSPreparationVisible)
        }
    }
}
