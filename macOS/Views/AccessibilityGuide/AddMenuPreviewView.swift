import AppKit
import SwiftUI

/// A small picture of the menu behind the add button, so people recognize KeyVox when it opens.
struct AddMenuPreviewView: View {
    let appURL: URL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recently Requested", comment: "Heading in the add menu on the System & App Protection Override page in macOS System Settings. Use the name macOS uses in this language.")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)

            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                    .resizable()
                    .frame(width: 22, height: 22)
                Text(verbatim: "KeyVox")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.black)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.yellow)
            )
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MacAppTheme.cardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(MacAppTheme.cardStroke, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }
}
