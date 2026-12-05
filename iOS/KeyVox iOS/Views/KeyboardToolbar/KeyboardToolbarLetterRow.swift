import KeyVoxTypingLanguageCatalog
import SwiftUI

/// The top letter row of the user's own keyboard, drawn under the toolbar on the Toolbar screen's
/// preview: the letters and key widths of the letter layout chosen for the language the keyboard
/// last typed in. Only the top of the row shows, dimmed and fading out, and it takes no touches.
struct KeyboardToolbarLetterRow: View {
    static let visibleHeight: CGFloat = 30
    private static let keyHeight: CGFloat = 46

    /// The row as the layout's file has it, or nil when the keyboard's data lacks the layout.
    let row: LetterKeyRow?
    let look: KeyboardToolbarLook
    let spacing: CGFloat

    var body: some View {
        GeometryReader { proxy in
            if let row, row.width > 0 {
                // The distance from one letter key's left edge to the next.
                let pitch = (proxy.size.width + spacing) / row.width
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(Array(row.items.enumerated()), id: \.offset) { _, item in
                        key(item)
                            .frame(width: max(pitch * item.width - spacing, 0), height: Self.keyHeight)
                    }
                }
            }
        }
        .frame(height: Self.visibleHeight, alignment: .top)
        .mask {
            LinearGradient(
                stops: [.init(color: .black, location: 0.1), .init(color: .clear, location: 0.96)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .opacity(0.3)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func key(_ item: LetterKeyRow.Item) -> some View {
        switch item {
        case .character(let text):
            ZStack(alignment: .top) {
                KeyboardToolbarKeyShape(look: look, showsShadow: false)
                Text(text)
                    .font(Font(KeyboardStyle.keyFont))
                    .foregroundStyle(look.keyLabel)
                    .padding(.top, 2)
            }
        case .shift, .delete:
            KeyboardToolbarKeyShape(look: look, showsShadow: false)
        case .padding:
            Color.clear
        }
    }
}
