import SwiftUI

/// A small strip showing the user's current toolbar on the Toolbar card of Keyboard settings: a
/// filled key shape for each button, the microphone's ringed circle with its microphone in its
/// spaces, and an outline for each empty space, in the keyboard's theme and the phone's appearance.
/// It draws no other glyphs, takes no touches, and is hidden from VoiceOver.
struct KeyboardToolbarMiniature: View {
    private static let height: CGFloat = 26
    private static let padding: CGFloat = 4
    private static let spacing: CGFloat = 3
    private static let shapeCornerRadius: CGFloat = 4
    private static let microphoneDiameter: CGFloat = 18
    private static let smallMicrophoneDiameter: CGFloat = 15

    let layout: KeyboardToolbarLayout
    let look: KeyboardToolbarLook

    var body: some View {
        GeometryReader { proxy in
            let geometry = KeyboardToolbarRowGeometry(
                width: proxy.size.width,
                height: proxy.size.height,
                spacing: Self.spacing
            )
            ZStack(alignment: .topLeading) {
                ForEach(layout.emptySpaces, id: \.self) { space in
                    RoundedRectangle(cornerRadius: Self.shapeCornerRadius)
                        .strokeBorder(look.neutral.opacity(0.45), lineWidth: 1)
                        .place(geometry.frame(ofColumns: space..<(space + 1)))
                }
                ForEach(KeyboardToolbarButton.allCases.filter(layout.contains), id: \.self) { button in
                    if let columns = layout.spaces(of: button) {
                        shape(of: button)
                            .place(geometry.frame(ofColumns: columns))
                    }
                }
            }
        }
        .padding(Self.padding)
        .frame(height: Self.height)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(look.backdrop)
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(AppTheme.cardStroke, lineWidth: 1)
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func shape(of button: KeyboardToolbarButton) -> some View {
        if button == .microphone {
            if layout.microphoneStyle == .square {
                RoundedRectangle(cornerRadius: Self.shapeCornerRadius)
                    .fill(look.microphoneBackground)
                    .overlay {
                        RoundedRectangle(cornerRadius: Self.shapeCornerRadius)
                            .strokeBorder(look.microphoneRing, lineWidth: 1.5)
                    }
                    .overlay {
                        Image("microphone-icon")
                            .resizable()
                            .renderingMode(.template)
                            .scaledToFit()
                            .frame(
                                width: Self.smallMicrophoneDiameter * KeyboardToolbarMicrophoneFace.iconScale,
                                height: Self.smallMicrophoneDiameter * KeyboardToolbarMicrophoneFace.iconScale
                            )
                            .foregroundStyle(look.microphoneForeground)
                    }
            } else {
                let diameter = layout.microphoneStyle == .largeCircle
                    ? Self.microphoneDiameter
                    : Self.smallMicrophoneDiameter
                Circle()
                    .fill(look.microphoneBackground)
                    .overlay { Circle().strokeBorder(look.microphoneRing, lineWidth: 1.5) }
                    .overlay {
                        Image("microphone-icon")
                            .resizable()
                            .renderingMode(.template)
                            .scaledToFit()
                            .frame(
                                width: diameter * KeyboardToolbarMicrophoneFace.iconScale,
                                height: diameter * KeyboardToolbarMicrophoneFace.iconScale
                            )
                            .foregroundStyle(look.microphoneForeground)
                    }
                    .frame(width: diameter, height: diameter)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            KeyboardToolbarKeyShape(look: look, cornerRadius: Self.shapeCornerRadius, showsShadow: false)
        }
    }
}
