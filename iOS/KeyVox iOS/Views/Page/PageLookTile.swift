import SwiftUI

extension View {
    /// A page option uses the standard button fill unless the row supplies its own background.
    func pageLookTile(
        isSelected: Bool = false,
        isEnabled: Bool = true,
        selectionColor: Color = .yellow,
        unselectedColor: Color? = nil
    ) -> some View {
        modifier(PageLookTile(
            isSelected: isSelected,
            isEnabled: isEnabled,
            fill: isSelected ? selectionColor : (unselectedColor ?? AppTheme.secondaryButtonFill)
        ))
    }
}

private struct PageLookTile: ViewModifier {
    static let cornerRadius: CGFloat = 10

    let isSelected: Bool
    let isEnabled: Bool
    let fill: Color

    func body(content: Content) -> some View {
        content
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .fill(fill)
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
