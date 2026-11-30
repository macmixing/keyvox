import UIKit

/// A suggestion bar slot that shows a word. A word that fits is laid out by the button itself,
/// centered between its side insets; a word too long for them is moved where
/// `KeyboardSuggestionTitlePlacement` puts it, showing its end, with its beginning faded out toward
/// the slot's leading edge and hidden past it.
final class KeyboardSuggestionWordButton: UIButton {
    /// How far in from the slot's leading edge a word too long for its slot reaches full strength.
    private static let fadeLength: CGFloat = 12

    private let sideInset: CGFloat
    /// Fades the word out toward the slot's leading edge, set only while the word is too long.
    private lazy var fadeMask: CAGradientLayer = {
        let mask = CAGradientLayer()
        mask.startPoint = CGPoint(x: 0, y: 0.5)
        mask.endPoint = CGPoint(x: 1, y: 0.5)
        mask.colors = [UIColor.clear.cgColor, UIColor.clear.cgColor, UIColor.black.cgColor, UIColor.black.cgColor]
        return mask
    }()

    /// - Parameter sideInset: The room the slot keeps on each side of a word that fits.
    init(configuration: UIButton.Configuration, sideInset: CGFloat) {
        self.sideInset = sideInset
        super.init(frame: .zero)
        self.configuration = configuration
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let titleLabel, let container = titleLabel.superview else { return }
        let wordSize = titleLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: titleLabel.bounds.height))
        guard titleLabel.text?.isEmpty == false,
              let placement = KeyboardSuggestionTitlePlacement(
                  wordWidth: wordSize.width,
                  slotWidth: bounds.width,
                  sideInset: sideInset,
                  fadeLength: Self.fadeLength
              ) else {
            titleLabel.layer.mask = nil
            return
        }
        let scale = max(traitCollection.displayScale, 1)
        let origin = convert(CGPoint(x: (placement.originX * scale).rounded() / scale, y: 0), to: container)
        titleLabel.frame = CGRect(
            x: origin.x,
            y: titleLabel.frame.minY,
            width: wordSize.width,
            height: titleLabel.frame.height
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = titleLabel.bounds
        fadeMask.locations = [0, placement.fadeStartX, placement.fadeEndX, wordSize.width].map {
            NSNumber(value: Double(min(max($0 / wordSize.width, 0), 1)))
        }
        CATransaction.commit()
        titleLabel.layer.mask = fadeMask
    }
}
