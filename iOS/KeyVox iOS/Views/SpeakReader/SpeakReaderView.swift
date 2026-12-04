import SwiftUI

/// The full-screen reader for a Speak transcript: the page, which scrolls under a navigation
/// toolbar that holds the reader's buttons, and a dock under the page that holds the playback
/// controls its presenter hands it, in the look `SpeakReaderLookStore` holds.
struct SpeakReaderView<Controls: View>: View {
    let text: String
    /// Changes when the transcript is another one, which starts the page from its top.
    let scrollID: UUID?
    let onClose: () -> Void
    let controls: Controls

    @EnvironmentObject private var lookStore: SpeakReaderLookStore
    @State private var isLookPanelPresented = false
    /// Whether the dock is showing. It shows each time the reader opens.
    @State private var showsDock = true

    init(
        text: String,
        scrollID: UUID?,
        onClose: @escaping () -> Void,
        @ViewBuilder controls: () -> Controls
    ) {
        self.text = text
        self.scrollID = scrollID
        self.onClose = onClose
        self.controls = controls()
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SpeakReaderPage(
                    text: text,
                    textSize: lookStore.textSize,
                    theme: lookStore.theme,
                    font: lookStore.font,
                    lineSpacing: lookStore.lineSpacing
                )
                .id(scrollID)

                if showsDock {
                    SpeakReaderDock(isOnLightPage: lookStore.theme.isLight) {
                        controls
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            // The page takes the dock's room as the dock leaves and gives it back as the dock returns.
            .animation(.easeInOut(duration: 0.25), value: showsDock)
            .background(lookStore.theme.pageColor.ignoresSafeArea())
            .speakReaderToolbar(
                text: text,
                tint: lookStore.theme.textColor,
                isLookPanelPresented: $isLookPanelPresented,
                showsDock: $showsDock,
                onClose: onClose
            ) {
                SpeakReaderLookPanel(
                    textSize: $lookStore.textSize,
                    theme: $lookStore.theme,
                    font: $lookStore.font,
                    lineSpacing: $lookStore.lineSpacing
                )
            }
        }
        .tint(.yellow)
        // The controls keep the app's dark look on every page; a light page only asks for a light
        // navigation toolbar and dark status bar content.
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(lookStore.theme.isLight ? .light : .dark)
    }
}
