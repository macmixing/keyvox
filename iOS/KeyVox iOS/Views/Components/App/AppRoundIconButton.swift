import SwiftUI

/// A round icon-only button in the secondary button colors, with a tap area larger than the
/// circle it draws.
struct AppRoundIconButton: View {
    static let diameter: CGFloat = 36
    private static let tapSize: CGFloat = 44

    let systemImage: String
    /// What VoiceOver reads, since the button shows no title.
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
                .frame(width: Self.diameter, height: Self.diameter)
                .background(Circle().fill(AppTheme.secondaryButtonFill))
                .overlay(Circle().stroke(AppTheme.secondaryButtonStroke, lineWidth: 1))
                .frame(width: Self.tapSize, height: Self.tapSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The tap area reaches past the circle without taking up layout space around it.
        .padding((Self.diameter - Self.tapSize) / 2)
        .accessibilityLabel(accessibilityLabel)
    }
}
