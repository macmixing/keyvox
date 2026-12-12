import UIKit

/// A full-cell target with just its mark drawn. The selection ring sits outside the dot.
final class KeyboardClipsDrawerFilterButton: UIControl {
    /// An image from the keyboard's assets, drawn in one color in a square of `side` points.
    private struct AssetMark: Equatable {
        let name: String
        let side: CGFloat
        let color: UIColor
    }

    private let mark = UIImageView()
    private let ring = UIView()
    private var symbolName: String?
    private var pointSize = ClipRowLook.symbolSize
    private var assetMark: AssetMark?
    private var lastRasterizedAssetPixelSize = CGSize.zero
    private var lastRasterizedAssetColor: UIColor?
    var scale: CGFloat = 1 {
        didSet {
            if scale != oldValue {
                updateSymbol()
                setNeedsLayout()
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        ring.isUserInteractionEnabled = false
        ring.isHidden = true
        addSubview(mark)
        addSubview(ring)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, KeyboardThemeTrait.self]) { (self: Self, _: UITraitCollection) in
            self.resetAssetImageCache()
            self.setNeedsLayout()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.5 : 1 }
    }

    func swatch(_ color: UIColor, selected: Bool) {
        mark.backgroundColor = color
        ring.isHidden = !selected
        updateSelection(selected)
        setNeedsLayout()
    }

    func symbol(_ name: String, size: CGFloat = ClipRowLook.symbolSize, color: UIColor, selected: Bool = false) {
        symbolName = name
        pointSize = size
        mark.tintColor = color
        updateSelection(selected)
        updateSymbol()
    }

    func asset(_ name: String, side: CGFloat, color: UIColor, selected: Bool) {
        let next = AssetMark(name: name, side: side, color: color)
        if next != assetMark {
            assetMark = next
            resetAssetImageCache()
        }
        updateSelection(selected)
        setNeedsLayout()
    }

    private func updateSelection(_ selected: Bool) {
        isSelected = selected
        accessibilityTraits = selected ? [.button, .selected] : .button
    }

    private func updateSymbol() {
        guard let symbolName else { return }
        let config = UIImage.SymbolConfiguration(pointSize: pointSize * scale, weight: isSelected ? .semibold : .medium)
        mark.image = UIImage(systemName: symbolName, withConfiguration: config)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let middle = CGPoint(x: bounds.midX, y: bounds.midY)
        if let assetMark {
            let side = assetMark.side * scale
            mark.bounds.size = CGSize(width: side, height: side)
            updateAssetImageIfNeeded()
        } else if symbolName != nil {
            mark.sizeToFit()
        } else {
            let side = ClipRowLook.swatchSide * scale
            mark.bounds.size = CGSize(width: side, height: side)
            mark.layer.cornerRadius = side / 2
            let line = 2 * scale
            let diameter = side + 2 * (1.5 * scale + line)
            ring.bounds.size = CGSize(width: diameter, height: diameter)
            ring.center = middle
            ring.layer.cornerRadius = diameter / 2
            ring.layer.borderWidth = line
            ring.layer.borderColor = KeyboardStyle.clipFilterSelectionColor.resolvedColor(with: traitCollection).cgColor
        }
        mark.center = middle
    }

    private func resetAssetImageCache() {
        lastRasterizedAssetPixelSize = .zero
        lastRasterizedAssetColor = nil
    }

    /// Draws the asset as a finished image at the mark's pixel size and in its resolved color,
    /// so the keyboard never tints a vector image live.
    private func updateAssetImageIfNeeded() {
        guard let assetMark else { return }
        let size = mark.bounds.size
        guard size.width > 0, size.height > 0, let baseImage = UIImage(named: assetMark.name) else { return }

        let screenScale = window?.screen.scale ?? UIScreen.main.scale
        let pixelSize = CGSize(width: (size.width * screenScale).rounded(), height: (size.height * screenScale).rounded())
        let resolvedColor = assetMark.color.resolvedColor(with: traitCollection)
        guard pixelSize != lastRasterizedAssetPixelSize ||
                lastRasterizedAssetColor?.isEqual(resolvedColor) != true else {
            return
        }

        let format = UIGraphicsImageRendererFormat(for: traitCollection)
        format.opaque = false
        format.scale = screenScale
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            baseImage.withRenderingMode(.alwaysOriginal).draw(in: rect)
            resolvedColor.setFill()
            UIRectFillUsingBlendMode(rect, .sourceIn)
        }

        lastRasterizedAssetPixelSize = pixelSize
        lastRasterizedAssetColor = resolvedColor
        mark.image = image.withRenderingMode(.alwaysOriginal)
    }
}
