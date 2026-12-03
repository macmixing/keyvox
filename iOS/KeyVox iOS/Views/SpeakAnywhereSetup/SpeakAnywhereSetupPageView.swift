import SwiftUI

/// One Speak Anywhere shortcut step, the same in the Speak sheets and the Speak settings cover:
/// a video page laid out like the dictation shortcut guide's, or the try-it page.
struct SpeakAnywhereSetupPageView: View {
    let page: SpeakAnywhereSetupPage
    let isActive: Bool

    var body: some View {
        if let videoAsset = page.videoAsset {
            ShortcutSetupVideoPageView(
                videoAsset: videoAsset,
                videoAccessibilityLabel: page.videoAccessibilityLabel,
                isActive: isActive
            )
        } else {
            SpeakAnywhereTryItView(isActive: isActive)
        }
    }
}
