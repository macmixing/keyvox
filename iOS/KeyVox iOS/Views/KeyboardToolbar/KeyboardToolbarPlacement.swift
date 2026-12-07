import SwiftUI

extension View {
    /// Puts the view at `frame` in a container aligned to its top leading corner.
    func place(_ frame: CGRect) -> some View {
        self.frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
    }
}
