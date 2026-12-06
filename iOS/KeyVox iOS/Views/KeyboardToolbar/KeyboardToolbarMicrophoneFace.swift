import SwiftUI

/// The keyboard's yellow-ringed microphone button, in its chosen shape, as large as fits its frame
/// up to `maximumDiameter`.
struct KeyboardToolbarMicrophoneFace: View {
    /// How wide the microphone is, as a share of the button's shorter side.
    static let iconScale: CGFloat = 0.65

    let look: KeyboardToolbarLook
    var style: KeyboardToolbarMicrophoneStyle = .largeCircle
    var maximumDiameter: CGFloat = 52
    var cornerRadius: CGFloat = KeyboardStyle.keyCornerRadius

    var body: some View {
        GeometryReader { proxy in
            let minSide = min(proxy.size.width, proxy.size.height, maximumDiameter)
            // The keyboard draws the button at this size and scales its lines with it.
            let scale = minSide / 52
            if style == .square {
                let ringWidth = 2 * scale
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(look.microphoneBackground)
                        .shadow(color: .black.opacity(0.18), radius: 5)
                    RoundedRectangle(cornerRadius: max(cornerRadius - ringWidth, 0))
                        .strokeBorder(look.microphoneInnerBorder, lineWidth: max(0.9 * scale, 0.5))
                        .padding(ringWidth)
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(look.microphoneRing, lineWidth: ringWidth)
                    microphoneIcon(side: minSide)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            } else {
                ZStack {
                    Circle()
                        .fill(look.microphoneBackground)
                        .shadow(color: .black.opacity(0.18), radius: 5)
                    Circle()
                        .strokeBorder(look.microphoneInnerBorder, lineWidth: max(0.9 * scale, 0.5))
                        .padding(2 * scale)
                    Circle()
                        .strokeBorder(look.microphoneRing, lineWidth: 2 * scale)
                    microphoneIcon(side: minSide)
                }
                .frame(width: minSide, height: minSide)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }

    private func microphoneIcon(side: CGFloat) -> some View {
        Image("microphone-icon")
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .frame(width: side * Self.iconScale, height: side * Self.iconScale)
            .foregroundStyle(look.microphoneForeground)
    }
}
