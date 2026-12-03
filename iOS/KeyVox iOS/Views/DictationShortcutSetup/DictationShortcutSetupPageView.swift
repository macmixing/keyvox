import SwiftUI

struct DictationShortcutSetupPageView: View {
    let page: DictationShortcutSetupPage
    let isActive: Bool
    let animatesShortcutIntroEntrance: Bool

    init(
        page: DictationShortcutSetupPage,
        isActive: Bool = true,
        animatesShortcutIntroEntrance: Bool = true
    ) {
        self.page = page
        self.isActive = isActive
        self.animatesShortcutIntroEntrance = animatesShortcutIntroEntrance
    }

    var body: some View {
        if let videoAsset = page.videoAsset {
            if page == .shortcutIntro {
                ShortcutIntroView(
                    purpose: .dictation,
                    videoAsset: videoAsset,
                    isActive: isActive,
                    animatesEntrance: animatesShortcutIntroEntrance
                )
            } else {
                ShortcutSetupVideoPageView(
                    videoAsset: videoAsset,
                    videoAccessibilityLabel: page.videoAccessibilityLabel,
                    isActive: isActive
                )
            }
        }
    }
}
