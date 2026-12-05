import SwiftUI

/// The keyboard's round, yellow-ringed microphone button, as large as fits its frame up to
/// `maximumDiameter`.
struct KeyboardToolbarMicrophoneFace: View {
    /// How wide the microphone is, as a share of the circle's diameter.
    static let iconScale: CGFloat = 0.65

    let look: KeyboardToolbarLook
    var maximumDiameter: CGFloat = 52

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height, maximumDiameter)
            // The keyboard draws the button at this size and scales its lines with it.
            let scale = diameter / 52
            ZStack {
                Circle()
                    .fill(look.microphoneBackground)
                    .shadow(color: .black.opacity(0.18), radius: 5)
                Circle()
                    .strokeBorder(look.microphoneInnerBorder, lineWidth: max(0.9 * scale, 0.5))
                    .padding(2 * scale)
                Circle()
                    .strokeBorder(look.microphoneRing, lineWidth: 2 * scale)
                Image("microphone-icon")
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .frame(width: diameter * Self.iconScale, height: diameter * Self.iconScale)
                    .foregroundStyle(look.microphoneForeground)
            }
            .frame(width: diameter, height: diameter)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
