import SwiftUI

/// A row of the look panel that picks one of a few options, each a tile with its own label.
struct SpeakReaderLookOptionRow<Option: Identifiable & Equatable, Label: View>: View {
    let options: [Option]
    @Binding var selection: Option
    /// What VoiceOver reads for an option.
    let accessibilityLabel: (Option) -> String
    @ViewBuilder let label: (Option) -> Label

    @Environment(\.appHaptics) private var appHaptics

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options) { option in
                Button {
                    guard selection != option else { return }
                    appHaptics.selection()
                    selection = option
                } label: {
                    label(option)
                        .speakReaderLookTile(isSelected: selection == option)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilityLabel(option))
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
    }
}
