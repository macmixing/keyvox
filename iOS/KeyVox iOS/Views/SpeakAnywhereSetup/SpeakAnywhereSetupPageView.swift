import SwiftUI

/// One Speak Anywhere shortcut step, the same in the Speak sheets and the Speak settings cover:
/// the intro page and video pages laid out like the dictation shortcut guide's, or the try-it page.
struct SpeakAnywhereSetupPageView: View {
    let page: SpeakAnywhereSetupPage
    let isActive: Bool

    var body: some View {
        if page == .shortcutIntro, let videoAsset = page.videoAsset {
            ShortcutIntroView(
                purpose: .speakAnywhere,
                videoAsset: videoAsset,
                isActive: isActive,
                animatesEntrance: true
            )
        } else if let videoAsset = page.videoAsset {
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
