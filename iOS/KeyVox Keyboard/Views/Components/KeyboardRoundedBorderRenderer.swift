import UIKit

final class KeyboardRoundedBorderRenderer {
    private let shapeLayer = CAShapeLayer()
    private unowned let containerView: UIView

    var strokeColor: CGColor? {
        get { shapeLayer.strokeColor }
        set { shapeLayer.strokeColor = newValue }
    }

    init(containerView: UIView) {
        self.containerView = containerView
        shapeLayer.fillColor = UIColor.clear.cgColor
        shapeLayer.lineJoin = .round
        containerView.layer.addSublayer(shapeLayer)
    }

    /// Draws the border around the container's bounds. Inside a change of size that eases in and
    /// out over `duration`, the border eases with the size instead of jumping to it.
    func updatePath(cornerRadius: CGFloat, borderWidth: CGFloat, easingOver duration: TimeInterval? = nil) {
        let scale = containerView.window?.screen.scale ?? UIScreen.main.scale
        let safeScale = max(scale, 1)
        let lineWidth = max(
            (borderWidth * safeScale).rounded() / safeScale,
            1 / safeScale
        )
        let inset = lineWidth / 2

        shapeLayer.frame = containerView.bounds
        shapeLayer.contentsScale = scale
        shapeLayer.lineWidth = lineWidth
        let path = UIBezierPath(
            roundedRect: containerView.bounds.insetBy(dx: inset, dy: inset),
            cornerRadius: max(cornerRadius - inset, 0)
        ).cgPath
        if let duration, let current = shapeLayer.presentation()?.path ?? shapeLayer.path {
            let ease = CABasicAnimation(keyPath: "path")
            ease.fromValue = current
            ease.toValue = path
            ease.duration = duration
            ease.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            shapeLayer.add(ease, forKey: "path")
        }
        shapeLayer.path = path
    }
}
