import KeyVoxClips
import SwiftUI

/// A clip's shape and color pickers, as they sit above the clip's text in the clip editor and
/// above Scratch's text while Add makes a new clip, with the chosen ones drawn for the page's
/// theme. Like the Clips drawer's filters, the options run outward from the keyboard
/// microphone's side.
struct ClipLookPickers: View {
    @Binding var clip: Clip
    let theme: PageTheme

    @EnvironmentObject private var settingsStore: AppSettingsStore
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        let selectionStyle = ClipPickerSelectionStyle(theme: theme)
        let startsAtRight = settingsStore.keyboardToolbarLayout.microphoneIsOnRight
        let reversed = startsAtRight != (layoutDirection == .rightToLeft)
        VStack(spacing: 6) {
            ClipShapePicker(selection: $clip.shape, color: clip.color, selectionStyle: selectionStyle, reversed: reversed)
            ClipColorPicker(selection: $clip.color, selectionColor: selectionStyle.tileColor, reversed: reversed)
        }
        .padding(.top, 8)
        .padding(.bottom, 16)
    }
}
