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
/// own top-bar leading `ToolbarItem`.
protocol PageToolbarLeadingContent {
    associatedtype LeadingToolbarContent: ToolbarContent

    @ToolbarContentBuilder
    func makeToolbarContent(tint: Color) -> LeadingToolbarContent
}

struct EmptyPageToolbarLeadingContent: PageToolbarLeadingContent {
    @ToolbarContentBuilder
    func makeToolbarContent(tint: Color) -> some ToolbarContent {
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
    func makeToolbarContent(tint: Color) -> some ToolbarContent {
        PageToolbarItem(placement: .topBarLeading) {
            content
                .environment(\.pageToolbarTint, tint)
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
    func makeToolbarContent(tint: Color) -> some ToolbarContent {
        first.makeToolbarContent(tint: tint)
        second.makeToolbarContent(tint: tint)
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
