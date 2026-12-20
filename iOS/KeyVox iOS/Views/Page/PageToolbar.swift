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
                isDrawerPresented: .constant(false),
                drawerItemIndex: 0,
                onDrawerDismissed: {},
                showsButtons: true,
                onClose: onClose,
                leadingItems: leadingItems(),
                lookPanel: lookPanel(),
                drawer: EmptyView()
            )
        )
    }

    /// A page toolbar whose caller-supplied leading item at `drawerItemIndex`, counting from 0,
    /// opens a drawer: a panel that grows out of that item and takes all the room beside the
    /// toolbar's buttons that `PageDrawerPlacement` gives it. `onDrawerDismissed` is called once the drawer has
    /// closed and is gone from the screen. While `showsButtons` is false the toolbar shows none of
    /// its buttons, for a page that shows its own in their place for a while.
    func pageToolbar<LeadingItems: PageToolbarLeadingContent, LookPanel: View, Drawer: View>(
        tint: Color,
        isLookPanelPresented: Binding<Bool>,
        isDrawerPresented: Binding<Bool>,
        drawerItemIndex: Int,
        onDrawerDismissed: @escaping () -> Void,
        showsButtons: Bool = true,
        onClose: @escaping () -> Void,
        @PageToolbarLeadingBuilder leadingItems: () -> LeadingItems,
        @ViewBuilder lookPanel: () -> LookPanel,
        @ViewBuilder drawer: () -> Drawer
    ) -> some View {
        modifier(
            PageToolbar(
                tint: tint,
                isLookPanelPresented: isLookPanelPresented,
                isDrawerPresented: isDrawerPresented,
                drawerItemIndex: drawerItemIndex,
                onDrawerDismissed: onDrawerDismissed,
                showsButtons: showsButtons,
                onClose: onClose,
                leadingItems: leadingItems(),
                lookPanel: lookPanel(),
                drawer: drawer()
            )
        )
    }
}

private struct PageToolbar<LeadingItems: PageToolbarLeadingContent, LookPanel: View, Drawer: View>: ViewModifier {
    /// The page's text color, which the buttons are drawn in.
    let tint: Color
    @Binding var isLookPanelPresented: Bool
    @Binding var isDrawerPresented: Bool
    /// Which caller-supplied leading item opens the drawer, counting from 0.
    let drawerItemIndex: Int
    let onDrawerDismissed: () -> Void
    let showsButtons: Bool
    let onClose: () -> Void
    let leadingItems: LeadingItems
    let lookPanel: LookPanel
    let drawer: Drawer

    /// Where the system drew the Reading Options button, on screen.
    @State private var lookButtonFrame: CGRect?
    /// Where the page's content is, on screen.
    @State private var contentFrame: CGRect = .zero

    /// Whether the system laid the buttons out in a row or in a column, which the look panel
    /// opens across so that it covers none of them. The buttons are in a column when Reading
    /// Options sits beside the page, as on an iPhone Duo's cover display, and in a row when it
    /// sits above it. Reading Options always stays on screen; the system can move the other
    /// buttons into its More menu, where their frames no longer say where the buttons are.
    private var buttonAxis: Axis {
        guard let lookButtonFrame, !contentFrame.isEmpty else { return .horizontal }
        let isBesidePage = lookButtonFrame.minX >= contentFrame.maxX || lookButtonFrame.maxX <= contentFrame.minX
        return isBesidePage ? .vertical : .horizontal
    }

    /// Where Reading Options is, in the page content's own space.
    private var lookButtonRect: CGRect {
        (lookButtonFrame ?? .zero).offsetBy(dx: -contentFrame.minX, dy: -contentFrame.minY)
    }

    func body(content: Content) -> some View {
        content
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onChange(of: geometry.frame(in: .global), initial: true) { _, frame in
                            contentFrame = frame
                        }
                }
            }
            .background {
                PageToolbarIconTintMarker()
            }
            // The look panel opens from where the system drew Reading Options, the drawer from where
            // it drew the drawer's button, and both place themselves: a popover attached to the toolbar button itself opens from where
            // that button would sit in a bar across the top, which is not where the system puts it
            // on an iPhone Duo, and a popover beside the Duo cover display's column of buttons is
            // kept well down the display. Reading Options also stands for the toolbar's buttons the
            // drawer sits beside: it is in their row or column, and its frame is the one known. The
            // look panel is laid over the page, so the keyboard stays up beside it, as it did beside
            // the popover; the drawer is presented, which puts the keyboard away while it is open.
            .background {
                PagePanelPresenter(
                    isPresented: $isLookPanelPresented,
                    sourceRect: lookButtonRect,
                    buttonsRect: lookButtonRect,
                    buttonAxis: buttonAxis,
                    keepsKeyboardUp: true,
                    followsScreenCorners: false,
                    outsideDismissal: .touch,
                    placement: { PageLookPanelPlacement.frame(in: $0) },
                    onDismissed: {},
                    panel: lookPanel
                )
            }
            .background {
                PagePanelPresenter(
                    isPresented: $isDrawerPresented,
                    sourceRect: lookButtonRect,
                    // The drawer grows out of the button that opens it, counted after Reading Options.
                    sourceItemIndex: 1 + drawerItemIndex,
                    buttonsRect: lookButtonRect,
                    buttonAxis: buttonAxis,
                    keepsKeyboardUp: false,
                    followsScreenCorners: true,
                    outsideDismissal: .tap,
                    placement: { PageDrawerPlacement.frame(in: $0) },
                    onDismissed: onDrawerDismissed,
                    panel: drawer
                )
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("")
                        .font(.appFont(22))
                }

                if showsButtons {
                    PageToolbarItem(placement: .topBarLeading) {
                        lookButton
                            .environment(\.pageToolbarTint, tint)
                    }

                    leadingItems.makeToolbarContent(tint: tint)

                    PageToolbarItem(placement: .topBarTrailing) {
                        closeButton
                            .environment(\.pageToolbarTint, tint)
                    }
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
