import SwiftUI

/// One toolbar item that keeps its own plain look instead of the system's shared background.
struct PageToolbarItem<Content: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    let content: Content

    init(placement: ToolbarItemPlacement, @ViewBuilder content: () -> Content) {
        self.placement = placement
        self.content = content()
    }

    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: placement) {
                content
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) {
                content
            }
        }
    }
}

/// One or more leading toolbar items that `PageToolbar` places after Reading Options, each as its
/// own top-bar leading `ToolbarItem`. Only the first item reports its on-screen frame so the
/// toolbar can tell whether the system laid the buttons out in a row or in a column.
protocol PageToolbarLeadingContent {
    associatedtype LeadingToolbarContent: ToolbarContent

    @ToolbarContentBuilder
    func makeToolbarContent(
        tint: Color,
        onFirstItemFrameChange: ((CGRect) -> Void)?
    ) -> LeadingToolbarContent
}

struct EmptyPageToolbarLeadingContent: PageToolbarLeadingContent {
    @ToolbarContentBuilder
    func makeToolbarContent(
        tint: Color,
        onFirstItemFrameChange: ((CGRect) -> Void)?
    ) -> some ToolbarContent {
        if false {
            ToolbarItem(placement: .topBarLeading) {
                EmptyView()
            }
        }
    }
}

struct PageToolbarLeadingItem<Content: View>: PageToolbarLeadingContent {
    let content: Content

    @ToolbarContentBuilder
    func makeToolbarContent(
        tint: Color,
        onFirstItemFrameChange: ((CGRect) -> Void)?
    ) -> some ToolbarContent {
        PageToolbarItem(placement: .topBarLeading) {
            if let onFirstItemFrameChange {
                content
                    .environment(\.pageToolbarTint, tint)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .global)
                    } action: { frame in
                        onFirstItemFrameChange(frame)
                    }
            } else {
                content
                    .environment(\.pageToolbarTint, tint)
            }
        }
    }
}

struct PageToolbarLeadingPair<
    First: PageToolbarLeadingContent,
    Second: PageToolbarLeadingContent
>: PageToolbarLeadingContent {
    let first: First
    let second: Second

    @ToolbarContentBuilder
    func makeToolbarContent(
        tint: Color,
        onFirstItemFrameChange: ((CGRect) -> Void)?
    ) -> some ToolbarContent {
        first.makeToolbarContent(tint: tint, onFirstItemFrameChange: onFirstItemFrameChange)
        second.makeToolbarContent(tint: tint, onFirstItemFrameChange: nil)
    }
}

@resultBuilder
enum PageToolbarLeadingBuilder {
    static func buildBlock() -> EmptyPageToolbarLeadingContent {
        EmptyPageToolbarLeadingContent()
    }

    static func buildExpression<Content: View>(_ content: Content) -> PageToolbarLeadingItem<Content> {
        PageToolbarLeadingItem(content: content)
    }

    static func buildPartialBlock<Content: PageToolbarLeadingContent>(
        first: Content
    ) -> Content {
        first
    }

    static func buildPartialBlock<
        Accumulated: PageToolbarLeadingContent,
        Next: PageToolbarLeadingContent
    >(
        accumulated: Accumulated,
        next: Next
    ) -> PageToolbarLeadingPair<Accumulated, Next> {
        PageToolbarLeadingPair(first: accumulated, second: next)
    }
}
