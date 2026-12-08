import SwiftUI

/// A page toolbar button in the system's own toolbar button style. The system only moves a button
/// into an iPhone Duo's status strip when it keeps that style; one with the plain button style
/// stays in a bar across the top of the page.
struct PageToolbarButton: View {
    let systemImage: String
    var weight: Font.Weight = .medium
    var isHighlighted: Bool = false
    let accessibilityLabel: String
    var onFrameChange: ((CGRect) -> Void)? = nil
    let action: () -> Void

    @Environment(\.pageToolbarTint) private var tint

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: weight))
                .foregroundStyle(tint.opacity(isHighlighted ? 1 : 0.58))
                .background {
                    if let onFrameChange {
                        GeometryReader { geometry in
                            Color.clear
                                .onChange(of: geometry.frame(in: .global), initial: true) { _, frame in
                                    onFrameChange(frame)
                                }
                        }
                    }
                }
        }
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct PageToolbarTintKey: EnvironmentKey {
    static let defaultValue: Color = .white
}

extension EnvironmentValues {
    /// The page's text color, which `PageToolbarButton` draws its icon in.
    var pageToolbarTint: Color {
        get { self[PageToolbarTintKey.self] }
        set { self[PageToolbarTintKey.self] = newValue }
    }
}
