import SwiftUI

extension View {
    /// A full-screen page's navigation toolbar: an inline bar with no title and no background,
    /// with Reading Options (which opens the look panel) first on the leading side followed by
    /// the caller's leading items, and Close alone on the trailing side. The system places the
    /// items on each device: on an iPhone Duo's cover display it moves them into the strip beside
    /// the status items, which leaves the page the full height.
    func pageToolbar<LeadingItems: PageToolbarLeadingContent, LookPanel: View>(
        tint: Color,
        isLookPanelPresented: Binding<Bool>,
        onClose: @escaping () -> Void,
        @PageToolbarLeadingBuilder leadingItems: () -> LeadingItems,
        @ViewBuilder lookPanel: () -> LookPanel
    ) -> some View {
        modifier(
            PageToolbar(
                tint: tint,
                isLookPanelPresented: isLookPanelPresented,
                onClose: onClose,
                leadingItems: leadingItems(),
                lookPanel: lookPanel()
            )
        )
    }
}

private struct PageToolbar<LeadingItems: PageToolbarLeadingContent, LookPanel: View>: ViewModifier {
    /// The page's text color, which the buttons are drawn in.
    let tint: Color
    @Binding var isLookPanelPresented: Bool
    let onClose: () -> Void
    let leadingItems: LeadingItems
    let lookPanel: LookPanel

    /// Where the system drew the Reading Options button, on screen.
    @State private var lookButtonFrame: CGRect?
    /// Where the system drew the first caller-supplied leading item, on screen.
    @State private var firstLeadingItemFrame: CGRect?
    /// Where the page's content starts, on screen.
    @State private var contentOrigin: CGPoint = .zero

    /// Whether the system laid the buttons out in a row or in a column, which the look panel
    /// opens across so that it covers none of them.
    private var buttonAxis: Axis {
        guard let lookButtonFrame, let firstLeadingItemFrame else { return .horizontal }
        let isRow = abs(firstLeadingItemFrame.midX - lookButtonFrame.midX) >= abs(firstLeadingItemFrame.midY - lookButtonFrame.midY)
        return isRow ? .horizontal : .vertical
    }

    func body(content: Content) -> some View {
        content
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onChange(of: geometry.frame(in: .global), initial: true) { _, frame in
                            contentOrigin = frame.origin
                        }
                }
            }
            // The look panel opens from where the system drew its button. A popover attached to
            // the toolbar button itself opens from where that button would sit in a bar across the
            // top, which is not where the system puts it on an iPhone Duo.
            .background {
                PageLookPanelPresenter(
                    isPresented: $isLookPanelPresented,
                    sourceRect: (lookButtonFrame ?? .zero).offsetBy(dx: -contentOrigin.x, dy: -contentOrigin.y),
                    buttonAxis: buttonAxis,
                    panel: lookPanel
                )
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("")
                        .font(.appFont(22))
                }

                PageToolbarItem(placement: .topBarLeading) {
                    lookButton
                        .environment(\.pageToolbarTint, tint)
                }

                leadingItems.makeToolbarContent(
                    tint: tint,
                    onFirstItemFrameChange: { firstLeadingItemFrame = $0 }
                )

                PageToolbarItem(placement: .topBarTrailing) {
                    closeButton
                        .environment(\.pageToolbarTint, tint)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var lookButton: some View {
        PageToolbarButton(
            systemImage: "textformat.size",
            isHighlighted: isLookPanelPresented,
            accessibilityLabel: PageCopy.readingOptions,
            onFrameChange: { lookButtonFrame = $0 }
        ) {
            isLookPanelPresented = true
        }
    }

    private var closeButton: some View {
        PageToolbarButton(
            systemImage: "xmark",
            weight: .semibold,
            accessibilityLabel: PageCopy.close,
            action: onClose
        )
    }
}
