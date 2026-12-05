import SwiftUI

/// The keyboard's round, yellow-ringed microphone button, as large as fits its frame up to
/// `maximumDiameter`.
struct KeyboardToolbarMicrophoneFace: View {
    let look: KeyboardToolbarLook
    var maximumDiameter: CGFloat = 52
    /// The lock that marks the microphone as fixed, on the Toolbar screen's preview.
    var showsLock = false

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
                    .frame(width: diameter * 0.65, height: diameter * 0.65)
                    .foregroundStyle(look.microphoneForeground)
            }
            .frame(width: diameter, height: diameter)
            .overlay(alignment: .topTrailing) {
                if showsLock {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(look.neutral)
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(look.backdrop))
                        .offset(x: 2, y: -2)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
