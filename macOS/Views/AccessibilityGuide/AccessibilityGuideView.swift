import SwiftUI

struct AccessibilityGuideView: View {
    @ObservedObject var model: AccessibilityGuideModel
    let appURL: URL
    let onClose: () -> Void

    private let width: CGFloat = 300
    private let iconSize: CGFloat = 84

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if model.isKeyVoxRecentlyRequested {
                chooseFromMenuSteps
            } else {
                chooseAppSteps
            }

            stepRow(number: 3) {
                Text("Click “Override System Protections”.", comment: "Step in the panel shown beside macOS System Settings. The quoted text is a macOS button; use the name macOS uses in this language.")
            }
            stepRow(number: 4) {
                Text("Click OK on each item, then “Allow System & App Protection Override”.", comment: "Step in the panel shown beside macOS System Settings. OK and the quoted text are macOS buttons; use the names macOS uses in this language.")
            }
        }
        .padding(20)
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .background(MacAppTheme.screenBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(MacAppTheme.windowStroke, lineWidth: 1)
        )
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("Turn on KeyVox", comment: "Title of the panel that guides people through allowing KeyVox in macOS System Settings. KeyVox is a brand name and stays in English.")
                .font(.appFont(22))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MacAppTheme.closeButtonForeground)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(MacAppTheme.cardFill))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Close", comment: "VoiceOver label for the close button on the panel that guides people through allowing KeyVox in macOS System Settings."))
        }
    }

    @ViewBuilder
    private var chooseFromMenuSteps: some View {
        stepRow(number: 1) {
            Text("Click the + button below the list.", comment: "First step in the panel shown beside the System & App Protection Override page in macOS System Settings.")
        }
        stepRow(number: 2) {
            Text("Choose KeyVox under “Recently Requested”.", comment: "Second step in the panel shown beside macOS System Settings. The quoted text is a heading in a macOS menu; use the name macOS uses in this language. KeyVox is a brand name and stays in English.")
        }
        AddMenuPreviewView(appURL: appURL)
    }

    @ViewBuilder
    private var chooseAppSteps: some View {
        stepRow(number: 1) {
            Text("Click the + button below the list, then “Choose App…”.", comment: "First step in the panel shown beside the System & App Protection Override page in macOS System Settings. The quoted text is a macOS menu item; use the name macOS uses in this language.")
        }
        stepRow(number: 2) {
            Text("Drag this icon into the window that opens, then click Add.", comment: "Second step in the panel shown beside macOS System Settings. The window is the macOS app picker and Add is its button; use the name macOS uses in this language.")
        }
        DraggableAppIconView(appURL: appURL)
            .frame(width: iconSize, height: iconSize)
            .background(PulsingGlowView().padding(8))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(MacAppTheme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(MacAppTheme.cardStroke, lineWidth: 1)
            )
    }

    private func stepRow<Label: View>(
        number: Int,
        @ViewBuilder label: () -> Label
    ) -> some View {
        HStack(spacing: 12) {
            Text(number, format: .number)
                .font(.appFont(14))
                .foregroundColor(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(MacAppTheme.accent.opacity(0.35)))

            label()
                .font(.appFont(14))
                .foregroundColor(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
