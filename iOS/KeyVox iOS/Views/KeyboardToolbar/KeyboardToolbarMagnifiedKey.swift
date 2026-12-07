import SwiftUI

/// The key a dragged button becomes: its face over the keyboard's backdrop with an accent border, a
/// soft shadow, and the button's name in a small pill on its top edge.
struct KeyboardToolbarMagnifiedKey: View {
    let button: KeyboardToolbarButton
    let look: KeyboardToolbarLook
    let vibe: KeyboardToolbarVibeTitle
    var microphoneStyle: KeyboardToolbarMicrophoneStyle = .largeCircle
    let showsName: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: KeyboardStyle.keyCornerRadius)
                .fill(look.backdrop)
            KeyboardToolbarKeyFace(button: button, look: look, vibe: vibe, microphoneStyle: microphoneStyle)
            RoundedRectangle(cornerRadius: KeyboardStyle.keyCornerRadius)
                .strokeBorder(look.accent, lineWidth: 1.5)
        }
        .shadow(color: .black.opacity(0.45), radius: 11, y: 10)
        .overlay(alignment: .top) {
            Text(button.name)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(look.onAccent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Capsule().fill(look.accent))
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                .alignmentGuide(.top) { $0[VerticalAlignment.center] + 1 }
                .opacity(showsName ? 1 : 0)
        }
    }
}
