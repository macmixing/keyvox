import SwiftUI

extension View {
    /// Draws a soft yellow glow around a card while `isActive`, to point the user at it.
    func appHighlightGlow(isActive: Bool) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                .stroke(Color.yellow.opacity(isActive ? 0.7 : 0), lineWidth: 1.5)
                .shadow(color: Color.yellow.opacity(isActive ? 0.55 : 0), radius: 14)
                .allowsHitTesting(false)
        }
    }
}
