import SwiftUI

/// The looping video above the cards of the keyboard's Languages settings while the keyboard has
/// several typing languages: a yellow dot slides across the space bar and the keys flip to the next
/// language. The keyboard's panel takes the cards' width, its clear margin reaching past them; in a
/// scroll view wider than it is tall, the panel is kept no taller than a share of the scroll view's
/// height and centered, so it does not fill the screen. VoiceOver reads its description.
struct KeyboardLanguageSwitchVideo: View {
    private enum Video {
        static let name = "LanguageSwitchHint"
        static let pixelWidth: CGFloat = 1170
        static let pixelHeight: CGFloat = 828
        /// The keyboard panel inside the video, within a clear margin of the same width on every side.
        static let panelPixelWidth: CGFloat = 1122
        static let panelPixelHeight: CGFloat = 780
    }

    /// The most of a wide scroll view's height the keyboard panel may take.
    private static let wideScrollViewPanelHeightShare: CGFloat = 0.4

    /// The size of the scroll view the video sits in; nil outside one.
    @State private var scrollViewSize: CGSize?

    var body: some View {
        Color.clear
            .aspectRatio(Video.panelPixelWidth / Video.panelPixelHeight, contentMode: .fit)
            .frame(maxWidth: maxPanelWidth ?? .infinity)
            .overlay {
                GeometryReader { geometry in
                    let scale = geometry.size.width / Video.panelPixelWidth
                    LoopingVideoPlayer(videoName: Video.name, isReady: .constant(false))
                        .frame(width: Video.pixelWidth * scale, height: Video.pixelHeight * scale)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGSize?.self) { proxy in
                proxy.bounds(of: .scrollView)?.size
            } action: { size in
                scrollViewSize = size
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(KeyboardLanguagesSettingsCopy.switchHintVideoDescription))
    }

    /// The widest the keyboard panel may be: in a scroll view wider than it is tall, the width that
    /// keeps it within its share of the scroll view's height; otherwise no limit.
    private var maxPanelWidth: CGFloat? {
        guard let scrollViewSize, scrollViewSize.width > scrollViewSize.height else { return nil }
        let maxPanelHeight = scrollViewSize.height * Self.wideScrollViewPanelHeightShare
        return maxPanelHeight * Video.panelPixelWidth / Video.panelPixelHeight
    }
}
