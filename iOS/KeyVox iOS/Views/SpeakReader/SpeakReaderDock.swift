import SwiftUI

/// The Speak reader's dock: an app card floating over the page, whatever the page's theme, that
/// holds Speak's playback controls.
struct SpeakReaderDock<Content: View>: View {
    /// Whether the dock sits on a light page, where it casts a shadow.
    let isOnLightPage: Bool
    @ViewBuilder let content: Content

    var body: some View {
        AppCard {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                .fill(AppTheme.screenBackground)
        )
        .shadow(color: .black.opacity(isOnLightPage ? 0.18 : 0), radius: 10, y: 4)
        .frame(maxWidth: SpeakReaderLayout.dockMaximumWidth)
        .padding(.horizontal, SpeakReaderLayout.dockSideMargin)
        .padding(.top, SpeakReaderLayout.dockTopPadding)
        .padding(.bottom, SpeakReaderLayout.dockBottomPadding)
        .frame(maxWidth: .infinity)
    }
}
