import SwiftUI

/// Page dots under a paged view: the current page's dot is yellow, and clicking a dot jumps
/// straight to its page.
struct MacPageIndicator: View {
    private static let dotSize: CGFloat = 7
    private static let dotSpacing: CGFloat = 8
    private static let dotClickHeight: CGFloat = 24

    let pageCount: Int
    let selectedIndex: Int
    let onSelectPage: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<pageCount, id: \.self) { index in
                Circle()
                    .fill(index == selectedIndex ? Color.yellow : Color.white.opacity(0.24))
                    .frame(width: Self.dotSize, height: Self.dotSize)
                    .frame(width: Self.dotSize + Self.dotSpacing, height: Self.dotClickHeight)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onSelectPage(index)
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Page \(selectedIndex + 1) of \(pageCount)", comment: "VoiceOver label for the page dots. The first number is the current page and the second is the total number of pages."))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where selectedIndex + 1 < pageCount:
                onSelectPage(selectedIndex + 1)
            case .decrement where selectedIndex > 0:
                onSelectPage(selectedIndex - 1)
            default:
                break
            }
        }
    }
}
