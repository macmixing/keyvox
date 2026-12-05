import SwiftUI

/// The small yellow New capsule that marks a toolbar button the current update adds
/// (`KeyboardToolbarNewButtons`): beside a card's title at the regular size, and on a gallery
/// tile's plate at the small size, with a shadow that lifts it off the plate.
struct KeyboardToolbarNewBadge: View {
    enum Size {
        case regular
        case small
    }

    var size = Size.regular

    var body: some View {
        Text(KeyboardToolbarCopy.newTitle)
            .font(.appFont(size == .regular ? 12 : 9))
            .foregroundStyle(.black)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, size == .regular ? 8 : 5)
            .padding(.top, size == .regular ? 4 : 2.5)
            .padding(.bottom, size == .regular ? 3 : 1.5)
            .background(Capsule().fill(.yellow))
            .shadow(color: .black.opacity(size == .small ? 0.3 : 0), radius: 2, y: 1)
    }
}
