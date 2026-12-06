import SwiftUI

struct AppActionButton: View {
    enum Style {
        case primary
        case secondary
        case destructive
    }

    enum Size {
        case regular
        case compact
    }

    let title: String
    var systemImage: String? = nil
    var systemImageColor: Color? = nil
    var systemImageWeight: Font.Weight = .regular
    let style: Style
    var minWidth: CGFloat? = nil
    var width: CGFloat? = nil
    var fillsWidth: Bool = false
    var size: Size = .regular
    /// The button's least height, in place of its size's.
    var height: CGFloat? = nil
    var fontSize: CGFloat = 14
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            buttonLabel
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .frame(
                    minWidth: fillsWidth ? nil : (width ?? minWidth),
                    idealWidth: fillsWidth ? nil : width,
                    maxWidth: fillsWidth ? .infinity : width,
                    minHeight: height ?? minHeight
                )
                .background(backgroundColor)
                .overlay {
                    if style == .secondary {
                        Capsule()
                            .stroke(AppTheme.secondaryButtonStroke, lineWidth: 1)
                    }
                }
                .clipShape(Capsule())
                .shadow(color: shadowColor, radius: 10)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }

    @ViewBuilder
    private var buttonLabel: some View {
        if let systemImage {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: fontSize, weight: systemImageWeight))
                    .foregroundStyle(systemImageColor ?? foregroundColor)

                Text(title)
                    .font(.appFont(fontSize))
                    .foregroundStyle(foregroundColor)
                    .lineLimit(titleLineLimit)
                    .minimumScaleFactor(titleMinimumScaleFactor)
            }
        } else {
            Text(title)
                .font(.appFont(fontSize))
                .foregroundStyle(foregroundColor)
                .multilineTextAlignment(.center)
                .lineLimit(titleLineLimit)
                .minimumScaleFactor(titleMinimumScaleFactor)
        }
    }

    /// A one-word title stays on one line and shrinks a little when space is tight, so it never splits mid-word.
    private var isSingleWordTitle: Bool {
        title.contains(where: \.isWhitespace) == false
    }

    private var titleLineLimit: Int? {
        isSingleWordTitle ? 1 : nil
    }

    private var titleMinimumScaleFactor: CGFloat {
        isSingleWordTitle ? 0.75 : 1
    }

    private var horizontalPadding: CGFloat {
        switch size {
        case .regular:
            return 28
        case .compact:
            return 18
        }
    }

    private var verticalPadding: CGFloat {
        switch size {
        case .regular:
            return 11
        case .compact:
            return 8
        }
    }

    private var minHeight: CGFloat {
        switch size {
        case .regular:
            return 54
        case .compact:
            return 36
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .primary:
            return isEnabled ? .black : .white.opacity(0.3)
        case .secondary:
            return isEnabled ? .white.opacity(0.9) : .white.opacity(0.3)
        case .destructive:
            return isEnabled ? .white : .white.opacity(0.3)
        }
    }

    private var backgroundColor: Color {
        switch style {
        case .primary:
            return isEnabled ? .yellow : Color.white.opacity(0.05)
        case .secondary:
            return isEnabled ? AppTheme.secondaryButtonFill : Color.white.opacity(0.05)
        case .destructive:
            return isEnabled ? .red : Color.white.opacity(0.05)
        }
    }

    private var shadowColor: Color {
        guard isEnabled else { return .clear }

        switch style {
        case .primary:
            return .yellow.opacity(0.3)
        case .destructive:
            return .red.opacity(0.3)
        case .secondary:
            return .clear
        }
    }
}
