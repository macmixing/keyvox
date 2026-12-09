import SwiftUI

/// The Speak reader's toolbar button that hides and shows its dock of playback controls.
struct SpeakReaderDockButton: View {
    /// The symbol size at which the button looks as large as Close's symbol.
    private static let symbolSize: CGFloat = 15.9

    @Binding var showsDock: Bool

    var body: some View {
        PageToolbarButton(
            systemImage: showsDock ? "rectangle.bottomthird.inset.filled" : "rectangle",
            size: Self.symbolSize,
            accessibilityLabel: showsDock ? SpeakReaderCopy.hidePlaybackControls : SpeakReaderCopy.showPlaybackControls
        ) {
            showsDock.toggle()
        }
    }
}
