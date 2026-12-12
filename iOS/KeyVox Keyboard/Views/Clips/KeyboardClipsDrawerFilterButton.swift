import UIKit

/// A full-cell target with just its mark drawn. The selection ring sits outside the dot.
final class KeyboardClipsDrawerFilterButton: UIControl {
    private let mark = UIImageView()
    private let ring = UIView()
    private var symbolName: String?
    private var pointSize = ClipRowLook.symbolSize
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
        if symbolName != nil {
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
}
