import SwiftUI

/// The Move row under a selected button on the Toolbar screen: the Move label over its hint,
/// beside one pill joining the left and right arrow buttons that move the button one space.
struct KeyboardToolbarMoveRow: View {
    let canMoveLeft: Bool
    let canMoveRight: Bool
    let moveLeft: () -> Void
    let moveRight: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(KeyboardToolbarCopy.moveTitle)
                    .font(.appFont(15))
                    .foregroundStyle(.white)
                Text(KeyboardToolbarCopy.moveHint)
                    .font(.appFont(13, variant: .light))
                    .foregroundStyle(.white.opacity(0.62))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) {
                arrow("chevron.left", label: KeyboardToolbarCopy.moveLeftTitle, isEnabled: canMoveLeft, action: moveLeft)
                Rectangle()
                    .fill(.white.opacity(0.14))
                    .frame(width: 1, height: 20)
                    .accessibilityHidden(true)
                arrow("chevron.right", label: KeyboardToolbarCopy.moveRightTitle, isEnabled: canMoveRight, action: moveRight)
            }
            .background(Capsule().fill(.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
            .clipShape(Capsule())
            .fixedSize()
        }
        .padding(.vertical, 10)
        .padding(.leading, 13)
        .padding(.trailing, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.09), lineWidth: 1))
    }

    private func arrow(_ systemImage: String, label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.yellow)
                .frame(width: 48, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isEnabled == false)
        .opacity(isEnabled ? 1 : 0.26)
        .accessibilityLabel(label)
    }
}
