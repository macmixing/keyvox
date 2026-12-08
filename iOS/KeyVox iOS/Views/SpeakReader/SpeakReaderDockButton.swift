import SwiftUI

/// The Speak reader's toolbar button that hides and shows its dock of playback controls.
struct SpeakReaderDockButton: View {
    @Binding var showsDock: Bool

    var body: some View {
        PageToolbarButton(
            systemImage: showsDock ? "rectangle.bottomthird.inset.filled" : "rectangle",
            accessibilityLabel: showsDock ? SpeakReaderCopy.hidePlaybackControls : SpeakReaderCopy.showPlaybackControls
        ) {
            showsDock.toggle()
        }
    }
}
