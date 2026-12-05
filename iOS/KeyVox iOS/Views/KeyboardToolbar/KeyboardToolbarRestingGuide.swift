import SwiftUI

/// The guidance under the Toolbar screen's preview while no button is selected: an arrows badge
/// beside the line saying buttons drag, over what tapping a button does.
struct KeyboardToolbarRestingGuide: View {
    let hasEmptySpace: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "arrow.left.and.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.yellow)
                .frame(width: 30, height: 30)
                .background(Circle().fill(AppTheme.accent.opacity(0.34)))
                .overlay(Circle().strokeBorder(AppTheme.accent.opacity(0.26), lineWidth: 1))
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(KeyboardToolbarCopy.restingDragHint)
                    .font(.appFont(14))
                    .foregroundStyle(.white.opacity(0.92))
                Text(hasEmptySpace ? KeyboardToolbarCopy.restingHint : KeyboardToolbarCopy.restingFullHint)
                    .font(.appFont(14, variant: .light))
                    .foregroundStyle(.white.opacity(0.66))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
        .padding(.bottom, 3)
    }
}
