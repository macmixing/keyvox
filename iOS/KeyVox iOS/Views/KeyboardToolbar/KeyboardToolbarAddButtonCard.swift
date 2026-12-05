import SwiftUI

/// The Add a Button card of the Toolbar screen, built like the Toolbar card of Keyboard settings:
/// the whole card is a button that opens the button gallery, with a filled plus in place of the
/// Toolbar card's chevron. A New badge follows the title while the gallery holds a new button.
struct KeyboardToolbarAddButtonCard: View {
    let hasNewButtons: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AppCard {
                HStack(alignment: .center, spacing: 12) {
                    SettingsRow(
                        icon: "hand.rays",
                        title: KeyboardToolbarCopy.addButtonTitle,
                        description: KeyboardToolbarCopy.addButtonDescription
                    ) {
                        if hasNewButtons {
                            KeyboardToolbarNewBadge()
                        }
                    } trailingContent: {
                        EmptyView()
                    }

                    Image(systemName: "plus.app.fill")
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundStyle(.yellow)
                        .frame(width: 56)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
