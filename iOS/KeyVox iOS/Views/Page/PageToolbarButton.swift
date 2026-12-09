import SwiftUI
import UIKit

/// A page toolbar button in the system's own toolbar button style. The system only moves a button
/// into an iPhone Duo's status strip when it keeps that style; one with the plain button style
/// stays in a bar across the top of the page.
///
/// A button labeled with its icon and its accessibility label as the title shows the icon in the
/// toolbar, and the system's More menu lists it by both when there is no room for it in the
/// toolbar; with its icon alone, the More menu is empty. The system draws a titled button itself,
/// though, so the frame of the SwiftUI label no longer says where the button is. A button that
/// reports its on-screen frame is therefore labeled with its icon alone, which only Reading
/// Options does: it always keeps its place in the toolbar.
struct PageToolbarButton: View {
    /// The side of an icon from the app's asset catalog, which matches a symbol at the buttons'
    /// size.
    private static let assetImageSide: CGFloat = 22
    private static let symbolSize: CGFloat = 18
    /// How strongly a turned-off button's icon shows the page's color.
    private static let disabledOpacity: Double = 0.25

    private enum Icon {
        case system(String, Font.Weight)
        case asset(String)
    }

    private let icon: Icon
    private let isHighlighted: Bool
    private let isEnabled: Bool
    private let accessibilityLabel: String
    private let onFrameChange: ((CGRect) -> Void)?
    private let action: () -> Void

    @Environment(\.pageToolbarTint) private var tint

    init(
        systemImage: String,
        weight: Font.Weight = .medium,
        isHighlighted: Bool = false,
        isEnabled: Bool = true,
        accessibilityLabel: String,
        onFrameChange: ((CGRect) -> Void)? = nil,
        action: @escaping () -> Void
    ) {
        self.icon = .system(systemImage, weight)
        self.isHighlighted = isHighlighted
        self.isEnabled = isEnabled
        self.accessibilityLabel = accessibilityLabel
        self.onFrameChange = onFrameChange
        self.action = action
    }

    /// A button drawn with a template image from the app's asset catalog.
    init(
        assetImage: String,
        isHighlighted: Bool = false,
        isEnabled: Bool = true,
        accessibilityLabel: String,
        onFrameChange: ((CGRect) -> Void)? = nil,
        action: @escaping () -> Void
    ) {
        self.icon = .asset(assetImage)
        self.isHighlighted = isHighlighted
        self.isEnabled = isEnabled
        self.accessibilityLabel = accessibilityLabel
        self.onFrameChange = onFrameChange
        self.action = action
    }

    @ViewBuilder
    var body: some View {
        if let onFrameChange {
            Button(action: action) {
                tintedImage
                    .background {
                        GeometryReader { geometry in
                            Color.clear
                                .onChange(of: geometry.frame(in: .global), initial: true) { _, frame in
                                    onFrameChange(frame)
                                }
                        }
                    }
            }
            .accessibilityLabel(accessibilityLabel)
        } else {
            Button(action: action) {
                Label {
                    Text(accessibilityLabel)
                } icon: {
                    if isEnabled {
                        image
                    } else {
                        disabledImage
                    }
                }
            }
            // The system draws a titled button's icon in the tint rather than in the label's own
            // color, in the toolbar and in its More menu alike, so the tint itself is the page's
            // color in the toolbar and the menu's text color in the menu.
            .tint(PageToolbarIconTint.tint(pageColor: iconColor))
            .disabled(!isEnabled)
            .accessibilityLabel(accessibilityLabel)
        }
    }

    private var tintedImage: some View {
        image
            .foregroundStyle(iconColor)
    }

    private var iconColor: Color {
        tint.opacity(isHighlighted ? 1 : 0.58)
    }

    @ViewBuilder
    private var image: some View {
        switch icon {
        case .system(let name, let weight):
            Image(systemName: name)
                .font(.system(size: Self.symbolSize, weight: weight))
        case .asset(let name):
            Image(name)
                .resizable()
                .scaledToFit()
                .frame(width: Self.assetImageSide, height: Self.assetImageSide)
        }
    }

    /// A turned-off button's icon. The system draws a turned-off button's icon in its own faint
    /// color for the toolbar's color scheme in place of the tint, so the icon keeps a color of
    /// its own: the page's color faded in the toolbar, and the menu's turned-off color in the
    /// More menu.
    @ViewBuilder
    private var disabledImage: some View {
        let color = PageToolbarIconTint.disabledColor(pageColor: tint.opacity(Self.disabledOpacity))
        switch icon {
        case .system(let name, let weight):
            if let symbol = UIImage(
                systemName: name,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: Self.symbolSize, weight: Self.symbolWeight(weight))
            ) {
                Image(uiImage: symbol.withTintColor(color, renderingMode: .alwaysOriginal))
            }
        case .asset(let name):
            if let asset = UIImage(named: name) {
                Image(uiImage: asset.withTintColor(color, renderingMode: .alwaysOriginal))
                    .resizable()
                    .scaledToFit()
                    .frame(width: Self.assetImageSide, height: Self.assetImageSide)
            }
        }
    }

    private static func symbolWeight(_ weight: Font.Weight) -> UIImage.SymbolWeight {
        switch weight {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .regular: .regular
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        default: .medium
        }
    }
}

private struct PageToolbarTintKey: EnvironmentKey {
    static let defaultValue: Color = .white
}

extension EnvironmentValues {
    /// The page's text color, which `PageToolbarButton` draws its icon in.
    var pageToolbarTint: Color {
        get { self[PageToolbarTintKey.self] }
        set { self[PageToolbarTintKey.self] = newValue }
    }
}
