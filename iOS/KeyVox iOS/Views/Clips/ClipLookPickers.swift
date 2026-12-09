import KeyVoxClips
import SwiftUI

/// A clip's shape and color pickers, as they sit above the clip's text in the clip editor and
/// above Scratch's text while Add makes a new clip, with the chosen ones drawn for the page's
/// theme.
struct ClipLookPickers: View {
    @Binding var clip: Clip
    let theme: PageTheme

    var body: some View {
        let selectionStyle = ClipPickerSelectionStyle(theme: theme)
        VStack(spacing: 6) {
            ClipShapePicker(selection: $clip.shape, color: clip.color, selectionStyle: selectionStyle)
            ClipColorPicker(selection: $clip.color, selectionColor: selectionStyle.tileColor)
        }
        .padding(.top, 8)
        .padding(.bottom, 16)
    }
}
