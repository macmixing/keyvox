import SwiftUI

/// A small strip showing the user's current toolbar on the Toolbar card of Keyboard settings: a
/// filled key shape for each button, an outline for each empty space, and the microphone's ringed
/// circle at its edge, in the keyboard's theme, the phone's appearance, and the hand setting. It
/// draws no glyphs, takes no touches, and is hidden from VoiceOver.
struct KeyboardToolbarMiniature: View {
    private static let height: CGFloat = 26
    private static let padding: CGFloat = 4
    private static let spacing: CGFloat = 3
    private static let shapeCornerRadius: CGFloat = 4
    private static let microphoneDiameter: CGFloat = 18

    let layout: KeyboardToolbarLayout
    let look: KeyboardToolbarLook
    let order: KeyboardToolbarScreenOrder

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
                        .place(geometry.frame(ofColumns: order.columns(ofStartSpace: space, spaceCount: 1)))
                }
                ForEach(KeyboardToolbarButton.allCases.filter(layout.contains), id: \.self) { button in
                    if let columns = order.columns(of: button, in: layout) {
                        KeyboardToolbarKeyShape(look: look, cornerRadius: Self.shapeCornerRadius, showsShadow: false)
                            .place(geometry.frame(ofColumns: columns))
                    }
                }
                Circle()
                    .fill(look.microphoneBackground)
                    .overlay { Circle().strokeBorder(look.microphoneRing, lineWidth: 1.5) }
                    .frame(width: Self.microphoneDiameter, height: Self.microphoneDiameter)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .place(geometry.frame(ofColumns: order.microphoneColumns))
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
}
