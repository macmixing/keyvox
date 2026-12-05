import SwiftUI

/// The full-width, red-tinted Remove button under a selected button on the Toolbar screen that
/// takes the button off the toolbar.
struct KeyboardToolbarRemoveButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .medium))
                    .accessibilityHidden(true)
                Text(KeyboardToolbarCopy.removeTitle)
                    .font(.appFont(15))
            }
            .foregroundStyle(.red)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Capsule().fill(.red.opacity(0.12)))
            .overlay(Capsule().strokeBorder(.red.opacity(0.28), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
