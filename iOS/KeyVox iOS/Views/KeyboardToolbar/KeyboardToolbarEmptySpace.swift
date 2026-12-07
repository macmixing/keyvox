import SwiftUI

/// An empty space on the Toolbar screen's preview: a key-shaped dashed outline with a plus, or a
/// solid outline with a faint fill while it is where the next button goes. A space a dragged
/// button opens shows the dashed outline alone.
struct KeyboardToolbarEmptySpace: View {
    enum Style {
        case open
        case highlighted
        /// A space a dragged button opens.
        case vacated
    }

    let look: KeyboardToolbarLook
    let style: Style

    var body: some View {
        ZStack {
            if style == .highlighted {
                KeyboardToolbarTargetOutline(look: look)
            } else {
                RoundedRectangle(cornerRadius: KeyboardStyle.keyCornerRadius)
                    .strokeBorder(look.neutral, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            if style != .vacated {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(look.accent)
            }
        }
        .contentShape(Rectangle())
    }
}

/// The solid accent outline with a faint accent fill that marks where a button will go.
struct KeyboardToolbarTargetOutline: View {
    let look: KeyboardToolbarLook

    var body: some View {
        RoundedRectangle(cornerRadius: KeyboardStyle.keyCornerRadius)
            .fill(look.accent.opacity(0.16))
            .overlay {
                RoundedRectangle(cornerRadius: KeyboardStyle.keyCornerRadius)
                    .strokeBorder(look.accent, lineWidth: 1.5)
            }
    }
}
