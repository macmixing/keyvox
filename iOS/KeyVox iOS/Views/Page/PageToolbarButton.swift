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
        /// A symbol, drawn at the point size given, or at the system's own toolbar size where
        /// none is.
        case system(String, Font.Weight, CGFloat?)
        /// An asset image, drawn at the side given, or at the image's own size where none is.
        case asset(String, CGFloat?)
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
        size: CGFloat? = nil,
        isHighlighted: Bool = false,
        isEnabled: Bool = true,
        accessibilityLabel: String,
        onFrameChange: ((CGRect) -> Void)? = nil,
        action: @escaping () -> Void
    ) {
        self.icon = .system(systemImage, weight, size)
        self.isHighlighted = isHighlighted
        self.isEnabled = isEnabled
        self.accessibilityLabel = accessibilityLabel
        self.onFrameChange = onFrameChange
        self.action = action
    }

    /// A button drawn with a template image from the app's asset catalog, drawn `side` points
    /// square where one is given.
    init(
        assetImage: String,
        side: CGFloat? = nil,
        isHighlighted: Bool = false,
        isEnabled: Bool = true,
        accessibilityLabel: String,
        onFrameChange: ((CGRect) -> Void)? = nil,
        action: @escaping () -> Void
    ) {
        self.icon = .asset(assetImage, side)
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
        case .system(let name, let weight, let size?):
            if let symbol = Self.symbolImage(name, weight: weight, size: size) {
                Image(uiImage: symbol.withRenderingMode(.alwaysTemplate))
            }
        case .system(let name, let weight, nil):
            Image(systemName: name)
                .font(.system(size: Self.symbolSize, weight: weight))
        case .asset(let name, let side?):
            if let sized = Self.assetImage(name, side: side) {
                Image(uiImage: sized.withRenderingMode(.alwaysTemplate))
            }
        case .asset(let name, nil):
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
        case .system(let name, let weight, let size):
            if let symbol = Self.symbolImage(name, weight: weight, size: size ?? Self.symbolSize) {
                Image(uiImage: symbol.withTintColor(color, renderingMode: .alwaysOriginal))
            }
        case .asset(let name, let side?):
            if let sized = Self.assetImage(name, side: side) {
                Image(uiImage: sized.withTintColor(color, renderingMode: .alwaysOriginal))
            }
        case .asset(let name, nil):
            if let asset = UIImage(named: name) {
                Image(uiImage: asset.withTintColor(color, renderingMode: .alwaysOriginal))
                    .resizable()
                    .scaledToFit()
                    .frame(width: Self.assetImageSide, height: Self.assetImageSide)
            }
        }
    }

    /// The symbol drawn at `size` points. The system draws a titled toolbar button's symbol at
    /// its own toolbar size, whatever font its label gives it, but draws an image at the image's
    /// own size.
    private static func symbolImage(_ name: String, weight: Font.Weight, size: CGFloat) -> UIImage? {
        UIImage(
            systemName: name,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: symbolWeight(weight))
        )
    }

    /// The asset image drawn `side` points square. The system draws a titled toolbar button's
    /// image at the image's own size, whatever frame its label gives it.
    private static func assetImage(_ name: String, side: CGFloat) -> UIImage? {
        guard let asset = UIImage(named: name) else { return nil }
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size).image { _ in
            asset.draw(in: CGRect(origin: .zero, size: size))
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
