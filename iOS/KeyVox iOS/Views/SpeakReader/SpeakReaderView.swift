import SwiftUI

/// The full-screen reader for a Speak transcript: the page, which scrolls under a navigation
/// toolbar that holds the reader's buttons, and a dock under the page that holds the playback
/// controls its presenter hands it, in the look `SpeakReaderLookStore` holds, which also keeps
/// whether the dock shows.
struct SpeakReaderView<Controls: View>: View {
    let text: String
    /// Changes when the transcript is another one, which starts the page from its top.
    let scrollID: UUID?
    let onClose: () -> Void
    let controls: Controls

    @EnvironmentObject private var lookStore: SpeakReaderLookStore
    @Environment(\.displayScale) private var displayScale
    @State private var isLookPanelPresented = ScreenshotCapture.reader
    @State private var captureLookPanelHeight: CGFloat = 0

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
        Group {
            if ScreenshotCapture.raisedReaderDock {
                GeometryReader { geometry in
                    let availableBottom = geometry.size.height + geometry.safeAreaInsets.top
                    let dockBottom = ScreenshotCapture.readerDockBottomY / displayScale
                    reader(bottomPadding: max(0, availableBottom - dockBottom - SpeakReaderLayout.dockBottomPadding))
                }
            } else {
                reader(bottomPadding: 0)
            }
        }
        .tint(.yellow)
        // The controls keep the app's dark look on every page; a light page only asks for a light
        // navigation toolbar and dark status bar content.
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(lookStore.theme.isLight ? .light : .dark)
    }

    private func reader(bottomPadding: CGFloat) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                SpeakReaderPage(
                    text: text,
                    textSize: lookStore.textSize,
                    theme: lookStore.theme,
                    font: lookStore.font,
                    lineSpacing: lookStore.lineSpacing,
                    captureLookPanelHeight: ScreenshotCapture.raisedReaderDock ? captureLookPanelHeight : nil
                )
                .id(scrollID)

                if lookStore.dockVisibility.isShown {
                    SpeakReaderDock(isOnLightPage: lookStore.theme.isLight) {
                        controls
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, bottomPadding)
            // The page takes the dock's room as the dock leaves and gives it back as the dock returns.
            .animation(.easeInOut(duration: 0.25), value: lookStore.dockVisibility)
            .background(lookStore.theme.pageColor.ignoresSafeArea())
            .overlay(alignment: .topLeading) {
                if ScreenshotCapture.reader && isLookPanelPresented {
                    lookPanel
                        .shadow(color: .black.opacity(0.115), radius: 17, y: 8)
                        .padding(.leading, 16)
                        .padding(.top, 4)
                        .onGeometryChange(for: CGFloat.self) { geometry in
                            geometry.size.height
                        } action: { height in
                            captureLookPanelHeight = height
                        }
                }
            }
            .speakReaderToolbar(
                text: text,
                tint: lookStore.theme.textColor,
                isLookPanelPresented: $isLookPanelPresented,
                showsDock: showsDock,
                onClose: onClose
            ) {
                lookPanel
            }
        }
    }

    private var lookPanel: some View {
        SpeakReaderLookPanel(
            textSize: $lookStore.textSize,
            theme: $lookStore.theme,
            font: $lookStore.font,
            lineSpacing: $lookStore.lineSpacing
        )
    }

    /// Whether the dock is showing, which the reader's dock button toggles.
    private var showsDock: Binding<Bool> {
        Binding(
            get: { lookStore.dockVisibility.isShown },
            set: { lookStore.dockVisibility = SpeakReaderDockVisibility(isShown: $0) }
        )
    }
}
