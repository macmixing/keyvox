import SwiftUI

/// The full-screen reader for a Speak transcript: the page, which runs to the top of the screen,
/// the top controls floating over its top leading corner, and a dock under it that holds the
/// playback controls its presenter hands it, in the look `SpeakReaderLookStore` holds.
struct SpeakReaderView<Controls: View>: View {
    let text: String
    /// Changes when the transcript is another one, which starts the page from its top.
    let scrollID: UUID?
    let onClose: () -> Void
    let controls: Controls

    @EnvironmentObject private var lookStore: SpeakReaderLookStore
    @EnvironmentObject private var hingePresence: AppHingePresence
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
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
        GeometryReader { proxy in
            let topInset = proxy.safeAreaInsets.top
            let controlsSitBesideStatusItems = SpeakReaderLayout.controlsSitBesideStatusItems(
                topInset: topInset,
                hasHinge: hingePresence.hasHinge,
                horizontalSizeClass: horizontalSizeClass,
                verticalSizeClass: verticalSizeClass
            )

            VStack(spacing: 0) {
                SpeakReaderPage(
                    text: text,
                    textSize: lookStore.textSize,
                    theme: lookStore.theme,
                    font: lookStore.font,
                    lineSpacing: lookStore.lineSpacing,
                    topInset: topInset,
                    topClearance: controlsSitBesideStatusItems ? 0 : SpeakReaderLayout.barButtonSize
                )
                .id(scrollID)
                .ignoresSafeArea(.container, edges: .top)

                if showsDock {
                    SpeakReaderDock(isOnLightPage: lookStore.theme.isLight) {
                        controls
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            // The page takes the dock's room as the dock leaves and gives it back as the dock returns.
            .animation(.easeInOut(duration: 0.25), value: showsDock)
            // The top controls float over the page and take no room of their own, so the text
            // scrolls on behind them to the top of the screen.
            .overlay(alignment: .topLeading) {
                SpeakReaderTopBar(
                    text: text,
                    tint: lookStore.theme.textColor,
                    pageColor: lookStore.theme.pageColor,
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
                .offset(
                    y: -SpeakReaderLayout.controlsRise(
                        topInset: topInset,
                        sitBesideStatusItems: controlsSitBesideStatusItems
                    )
                )
                .accessibilitySortPriority(1)
            }
        }
        .background(lookStore.theme.pageColor.ignoresSafeArea())
        .tint(.yellow)
        // The controls keep the app's dark look on every page; a light page only asks for dark
        // status bar content.
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(lookStore.theme.isLight ? .light : .dark)
    }
}
