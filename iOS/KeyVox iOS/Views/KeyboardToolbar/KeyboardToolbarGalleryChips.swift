import SwiftUI

/// The gallery's row of group chips, which scrolls sideways: All, then one chip for each group that
/// holds a button. No chip is selected while the search field holds text.
struct KeyboardToolbarGalleryChips: View {
    /// The chosen group, or nil for All.
    let selection: KeyboardToolbarButtonGroup?
    let isSearching: Bool
    let onChoose: (KeyboardToolbarButtonGroup?) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(KeyboardToolbarCopy.allGroupsTitle, group: nil)
                ForEach(KeyboardToolbarButtonGroup.shown, id: \.self) { group in
                    chip(group.name, group: group)
                }
            }
            .padding(.horizontal, AppTheme.screenPadding)
        }
    }

    private func chip(_ title: String, group: KeyboardToolbarButtonGroup?) -> some View {
        let isSelected = isSearching == false && selection == group
        return Button {
            onChoose(group)
        } label: {
            Text(title)
                .font(.appFont(14))
                .foregroundStyle(isSelected ? .black : .white.opacity(0.9))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(Capsule().fill(isSelected ? Color.yellow : AppTheme.secondaryButtonFill))
                .overlay {
                    if isSelected == false {
                        Capsule().strokeBorder(AppTheme.secondaryButtonStroke, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
