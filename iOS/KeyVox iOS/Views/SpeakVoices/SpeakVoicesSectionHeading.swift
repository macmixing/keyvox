import SwiftUI

/// The heading over a card of voices on the KeyVox Speak voices screen, with an optional button
/// at its trailing end.
struct SpeakVoicesSectionHeading: View {
    let title: String
    /// The trailing button's title; nil for no button.
    var actionTitle: String? = nil
    var onAction: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.appFont(15, variant: .light))
                .foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .leading)

            if let actionTitle {
                Button(action: onAction) {
                    Text(actionTitle)
                        .font(.appFont(15))
                        .foregroundStyle(.yellow)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, AppTheme.cardPadding)
    }
}
