import SwiftUI

/// One icon row, with a title, a description, or both, on a KeyVox Vibes page.
struct KeyVoxVibesRowView: View {
    enum Icon {
        case vibesLogo
        case system(String)
    }

    let icon: Icon
    var title: String?
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(AppTheme.accent.opacity(0.4))
                    .frame(width: 34, height: 34)

                switch icon {
                case .vibesLogo:
                    Image("vibes-logo")
                        .resizable()
                        .renderingMode(.template)
                        .scaledToFit()
                        .foregroundStyle(.yellow)
                        .frame(width: 18, height: 18)
                case .system(let name):
                    Image(systemName: name)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.yellow)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title)
                        .font(.appFont(17, variant: .medium))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(subtitle)
                    .font(.appFont(15, variant: .light))
                    .foregroundStyle(.white.opacity(title == nil ? 0.85 : 0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.rowCornerRadius)
                .fill(AppTheme.rowFill)
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.rowCornerRadius)
                        .stroke(AppTheme.rowStroke, lineWidth: 1)
            )
        )
    }
}
