import SwiftUI

/// A shortcut guide page that is one instructional video, laid out the same way in the dictation
/// shortcut guide and the Speak Anywhere steps: the video sits at the top of the page across its
/// width, and its translated caption sits under it when the app isn't showing the language the
/// video was made in.
struct ShortcutSetupVideoPageView: View {
    private enum Layout {
        static let videoHorizontalInset: CGFloat = 5
        static let videoTopInset: CGFloat = -8
        static let captionHorizontalInset: CGFloat = 20
        static let captionTopInset: CGFloat = 8
        static let captionFadeHeight: CGFloat = 48
    }

    let videoAsset: DictationShortcutSetupVideoAsset
    /// The sentence drawn into the video.
    let videoAccessibilityLabel: String?
    let isActive: Bool

    var body: some View {
        if let caption {
            VStack(spacing: 0) {
                video
                    .mask {
                        VStack(spacing: 0) {
                            Rectangle()
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: Layout.captionFadeHeight)
                        }
                    }

                SetupVideoCaptionView(text: caption)
                    .padding(.horizontal, Layout.captionHorizontalInset)
                    .padding(.top, Layout.captionTopInset)
                    .appReadableWidth(horizontalPadding: Layout.captionHorizontalInset)
            }
        } else {
            video
        }
    }

    /// The video's sentence, shown under it when the app isn't showing the language the video was made in.
    private var caption: String? {
        SetupVideoCaption.isShown ? videoAccessibilityLabel : nil
    }

    private var video: some View {
        ZStack {
            GeometryReader { geometry in
                let viewportWidth = fittedViewportWidth(in: geometry.size)
                let videoWidth = videoAsset.width(
                    forViewportWidth: viewportWidth
                )
                let videoHeight = videoAsset.height(forWidth: videoWidth)

                ZStack {
                    DictationShortcutSetupVideoView(
                        asset: videoAsset,
                        isActive: isActive
                    )
                    .frame(width: videoWidth, height: videoHeight)
                }
                .frame(width: geometry.size.width, height: videoHeight)
                .clipped()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(videoAccessibilityLabel ?? ""))
                .accessibilityHidden(videoAccessibilityLabel == nil || caption != nil)
                .position(
                    x: geometry.size.width / 2,
                    y: Layout.videoTopInset + (videoHeight / 2)
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The page's width less the video's insets. On iPad the video is also kept no taller than
    /// the page, so the whole recording stays in view on wide windows.
    private func fittedViewportWidth(in pageSize: CGSize) -> CGFloat {
        let widthLimit = max(pageSize.width - (Layout.videoHorizontalInset * 2), 0)
        guard AppDevice.isPad else { return widthLimit }

        let heightLimit = videoAsset.viewportWidth(forHeight: pageSize.height - Layout.videoTopInset)
        return min(widthLimit, max(heightLimit, 0))
    }
}
