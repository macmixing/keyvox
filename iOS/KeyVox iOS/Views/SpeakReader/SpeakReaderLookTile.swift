import SwiftUI

extension View {
    /// The tile behind one choice in the Speak reader's look panel: yellow with dark content when
    /// it is the chosen one, a quiet fill with light content otherwise.
    func speakReaderLookTile(isSelected: Bool = false, isEnabled: Bool = true) -> some View {
        modifier(SpeakReaderLookTile(isSelected: isSelected, isEnabled: isEnabled))
    }
}

private struct SpeakReaderLookTile: ViewModifier {
    static let cornerRadius: CGFloat = 10

    let isSelected: Bool
    let isEnabled: Bool

    func body(content: Content) -> some View {
        content
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .fill(isSelected ? Color.yellow : AppTheme.secondaryButtonFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
    }

    private var foregroundColor: Color {
        if isSelected {
            return .black
        }
        return .white.opacity(isEnabled ? 0.9 : 0.3)
    }
}
