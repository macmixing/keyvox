import SwiftUI

/// The looping video above the cards of the keyboard's Languages settings while the keyboard has
/// several typing languages: a yellow dot slides across the space bar and the keys flip to the next
/// language. The keyboard's panel takes the cards' width, its clear margin reaching past them.
/// VoiceOver reads its description.
struct KeyboardLanguageSwitchVideo: View {
    private enum Video {
        static let name = "LanguageSwitchHint"
        static let pixelWidth: CGFloat = 1170
        static let pixelHeight: CGFloat = 828
        /// The keyboard panel inside the video, within a clear margin of the same width on every side.
        static let panelPixelWidth: CGFloat = 1122
        static let panelPixelHeight: CGFloat = 780
    }

    var body: some View {
        Color.clear
            .aspectRatio(Video.panelPixelWidth / Video.panelPixelHeight, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geometry in
                    let scale = geometry.size.width / Video.panelPixelWidth
                    LoopingVideoPlayer(videoName: Video.name, isReady: .constant(false))
                        .frame(width: Video.pixelWidth * scale, height: Video.pixelHeight * scale)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(KeyboardLanguagesSettingsCopy.switchHintVideoDescription))
    }
}
