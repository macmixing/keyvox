import SwiftUI

/// A soft yellow light that breathes behind the icon people need to drag.
struct PulsingGlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBright = false

    var body: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.yellow)
            .padding(isBright ? -4 : 0)
            .blur(radius: 8)
            .opacity(isBright ? 0.9 : 0.4)
            .animation(reduceMotion ? nil : .easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: isBright)
            .onAppear { isBright = true }
    }
}
