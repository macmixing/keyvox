import SwiftUI

/// The gallery's row of chips, which scrolls sideways: All, then New while a button is marked new,
/// then one chip for each group that holds a button. No chip is selected while the search field
/// holds text.
struct KeyboardToolbarGalleryChips: View {
    let selection: KeyboardToolbarGalleryFilter
    let showsNew: Bool
    let isSearching: Bool
    let onChoose: (KeyboardToolbarGalleryFilter) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(KeyboardToolbarCopy.allGroupsTitle, filter: .all)
                if showsNew {
                    chip(KeyboardToolbarCopy.newTitle, filter: .new)
                }
                ForEach(KeyboardToolbarButtonGroup.shown, id: \.self) { group in
                    chip(group.name, filter: .group(group))
                }
            }
            .padding(.horizontal, AppTheme.screenPadding)
        }
    }

    private func chip(_ title: String, filter: KeyboardToolbarGalleryFilter) -> some View {
        let isSelected = isSearching == false && selection == filter
        return Button {
            onChoose(filter)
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
