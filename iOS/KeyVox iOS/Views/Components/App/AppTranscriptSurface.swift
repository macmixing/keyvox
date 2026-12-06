import SwiftUI

extension View {
    /// The surface of a Home transcript box: a rounded cut-out in its card, filled with the screen's
    /// own background and clipped to its shape.
    func appTranscriptSurface() -> some View {
        background(
            RoundedRectangle(cornerRadius: AppTheme.rowCornerRadius)
                .fill(AppTheme.screenBackground)
        )
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.rowCornerRadius))
    }
}
