import SwiftUI

/// The shape of a keyboard key, filled and outlined as the keyboard draws it.
struct KeyboardToolbarKeyShape: View {
    let look: KeyboardToolbarLook
    var cornerRadius: CGFloat = KeyboardStyle.keyCornerRadius
    var showsShadow = true

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(look.keyFill)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(look.keyBorder, lineWidth: KeyboardStyle.keyBorderWidth)
            }
            .shadow(
                color: .black.opacity(showsShadow ? Double(KeyboardStyle.keyShadow.opacity) : 0),
                radius: KeyboardStyle.keyShadow.radius,
                y: KeyboardStyle.keyShadow.offset.height
            )
    }
}

/// A toolbar button drawn as its key on the keyboard: the real key fill, border, and glyph for the
/// theme and appearance, or the microphone's round button. The Vibes key shows the user's current
/// style name, with the Vibes mark beside it while no style is chosen, as on the keyboard. Its
/// glyphs keep the keyboard's sizes at every text size.
struct KeyboardToolbarKeyFace: View {
    let button: KeyboardToolbarButton
    let look: KeyboardToolbarLook
    let vibe: KeyboardToolbarVibeTitle
    var microphoneStyle: KeyboardToolbarMicrophoneStyle = .largeCircle

    var body: some View {
        if button == .microphone {
            KeyboardToolbarMicrophoneFace(look: look, style: microphoneStyle)
        } else {
            ZStack {
                KeyboardToolbarKeyShape(look: look)
                glyph
                    .foregroundStyle(look.keyLabel)
            }
        }
    }

    @ViewBuilder
    private var glyph: some View {
        if button == .vibes {
            HStack(spacing: 4) {
                if vibe.showsMark {
                    Image("vibes-logo")
                        .resizable()
                        .renderingMode(.template)
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                }
                Text(vibe.title)
                    .font(.system(size: 17))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 6)
        } else {
            switch button.icon {
            case .system(let name):
                Image(systemName: name)
                    .font(.system(size: 18, weight: .regular))
            case .asset(let name):
                Image(name)
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .frame(width: 22, height: 22)
            }
        }
    }
}

/// What the Vibes key shows: the current style's name, and whether the Vibes mark sits beside it.
struct KeyboardToolbarVibeTitle: Equatable {
    let title: String
    let showsMark: Bool
}
