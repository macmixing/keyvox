import SwiftUI

/// The Button Style card shown above the Move row when the microphone is selected on the Toolbar
/// screen: Large Circle, Small Circle, and Square side by side, each drawn as the real button,
/// with a white outline around the chosen one. Large Circle dims and explains itself when the
/// toolbar has no empty space to make room for it.
struct KeyboardToolbarMicrophoneStyleRow: View {
    private static let largeOptionSize: CGFloat = 52
    private static let compactOptionSize: CGFloat = 36

    let selectedStyle: KeyboardToolbarMicrophoneStyle
    let canChooseLargeCircle: Bool
    let look: KeyboardToolbarLook
    let choose: (KeyboardToolbarMicrophoneStyle) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(KeyboardToolbarCopy.buttonStyleTitle)
                .font(.appFont(15))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(alignment: .center, spacing: 16) {
                option(.largeCircle)
                option(.smallCircle)
                option(.square)
            }
            // Large Circle is always leftmost, in every language direction.
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: .infinity, alignment: .center)

            if canChooseLargeCircle == false {
                InlineWarningRow(text: KeyboardToolbarCopy.largeCircleNeedsRoom)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 13)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.09), lineWidth: 1))
    }

    private func option(_ style: KeyboardToolbarMicrophoneStyle) -> some View {
        let isSelected = selectedStyle == style
        let isEnabled = style != .largeCircle || canChooseLargeCircle
        let size = style == .largeCircle ? Self.largeOptionSize : Self.compactOptionSize
        return Button {
            choose(style)
        } label: {
            KeyboardToolbarMicrophoneFace(look: look, style: style, maximumDiameter: size)
                .frame(width: size, height: size)
                .padding(6)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: KeyboardStyle.keyCornerRadius + 1.5)
                            .stroke(.white, lineWidth: 1.5)
                            .padding(-0.75)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isEnabled == false)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(style.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
