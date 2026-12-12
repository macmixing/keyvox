import SwiftUI

extension View {
    /// The tile behind one choice in a page's look panel: `selectionColor` with dark content when
    /// it is the chosen one, a quiet fill with light content otherwise.
    func pageLookTile(
        isSelected: Bool = false,
        isEnabled: Bool = true,
        selectionColor: Color = .yellow
    ) -> some View {
        modifier(PageLookTile(isSelected: isSelected, isEnabled: isEnabled, selectionColor: selectionColor))
    }
}

private struct PageLookTile: ViewModifier {
    static let cornerRadius: CGFloat = 10

    let isSelected: Bool
    let isEnabled: Bool
    let selectionColor: Color

    func body(content: Content) -> some View {
        content
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .fill(isSelected ? selectionColor : AppTheme.secondaryButtonFill)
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
