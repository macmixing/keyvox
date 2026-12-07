import SwiftUI

extension View {
    /// The edge of the Speak reader's look panel: its rounded corners, and the light a glass edge
    /// catches along the top and the bottom.
    func speakReaderLookPanelEdge() -> some View {
        modifier(SpeakReaderLookPanelEdge())
    }
}

private struct SpeakReaderLookPanelEdge: ViewModifier {
    /// How much of the light is left at each step from an edge that faces up or down to one that
    /// faces sideways, around a corner.
    private static let falloff: [Gradient.Stop] = [
        .init(color: .white, location: 0),
        .init(color: .white.opacity(0.5625), location: 0.25),
        .init(color: .white.opacity(0.25), location: 0.5),
        .init(color: .white.opacity(0.0625), location: 0.75),
        .init(color: .clear, location: 1),
    ]

    /// The color of the light on the edge: white with the panel's own blue in it.
    private static let light = Color(red: 0.74, green: 0.73, blue: 1)

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: SpeakReaderLayout.lookPanelCornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .clipShape(shape)
            .overlay {
                ZStack {
                    shape
                        .strokeBorder(Self.light.opacity(0.09), lineWidth: 3)
                        .blur(radius: 1.5)

                    shape
                        .strokeBorder(Self.light.opacity(0.24), lineWidth: 1)
                }
                .mask { topAndBottom }
                .clipShape(shape)
                .allowsHitTesting(false)
            }
    }

    /// Full along the top and the bottom, fading out around the corners toward the sides.
    private var topAndBottom: some View {
        VStack(spacing: 0) {
            LinearGradient(stops: Self.falloff, startPoint: .top, endPoint: .bottom)
                .frame(height: SpeakReaderLayout.lookPanelCornerRadius)

            Spacer(minLength: 0)

            LinearGradient(stops: Self.falloff, startPoint: .bottom, endPoint: .top)
                .frame(height: SpeakReaderLayout.lookPanelCornerRadius)
        }
    }
}
