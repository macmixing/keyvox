import SwiftUI

/// The search field of the button gallery, in the look of the language lists' search field, with a
/// button that empties it while it holds text and keeps it focused.
struct KeyboardToolbarGallerySearchField: View {
    @Binding var text: String
    let isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.5))
                .accessibilityHidden(true)

            TextField(KeyboardToolbarCopy.searchPlaceholder, text: $text)
                .font(.appFont(17, variant: .light))
                .foregroundStyle(.white)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(isFocused)
                .onSubmit { isFocused.wrappedValue = false }

            if text.isEmpty == false {
                Button {
                    text = ""
                    isFocused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(KeyboardToolbarCopy.clearSearchLabel)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, text.isEmpty ? 16 : 8)
        .frame(minHeight: 50)
        .background(AppTheme.cardFill)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
    }
}
