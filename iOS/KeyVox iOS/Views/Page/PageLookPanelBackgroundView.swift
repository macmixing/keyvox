import SwiftUI
import UIKit

/// What is drawn behind a page's panel, the look panel or a drawer: its soft shadow and the thin
/// dark line around its edge.
final class PageLookPanelBackgroundView: UIView {
    private static let outlineWidth: CGFloat = 0.5
    /// How dark the outline is where the edge faces up or down, and where it faces sideways.
    private static let outlineOpacityRange: ClosedRange<CGFloat> = 0.12...0.36
    /// How much of the way from the first to the second the outline is at each step around a
    /// corner.
    private static let outlineSteps: [(location: CGFloat, amount: CGFloat)] = [
        (0, 0), (0.25, 0.4375), (0.5, 0.75), (0.75, 0.9375), (1, 1),
    ]

    private let corners: PagePanelCorners
    private let outline = CAGradientLayer()
    private let outlineShape = CAShapeLayer()

    init(corners: PagePanelCorners) {
        self.corners = corners
        super.init(frame: .zero)
        outlineShape.fillColor = nil
        outlineShape.strokeColor = UIColor.black.cgColor
        outlineShape.lineWidth = Self.outlineWidth
        outline.mask = outlineShape
        layer.addSublayer(outline)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let panelFrame = bounds

        layer.shadowPath = corners.shape.path(in: panelFrame).cgPath
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.115
        layer.shadowRadius = 17
        layer.shadowOffset = CGSize(width: 0, height: 8)

        // The outline lies just outside the panel, so its layer reaches past this view by its
        // width, and the panel's frame is moved into that layer's own space.
        let width = Self.outlineWidth
        outline.frame = bounds.insetBy(dx: -width, dy: -width)
        outlineShape.frame = outline.bounds
        let panelFrameInOutline = panelFrame.offsetBy(dx: width, dy: width)
        outlineShape.path = corners.shape.inset(by: -width / 2).path(in: panelFrameInOutline).cgPath
        setOutlineGradient(for: panelFrameInOutline)
    }

    /// The outline is lightest along the top and the bottom and darkens around the corners toward
    /// the sides.
    private func setOutlineGradient(for panelFrame: CGRect) {
        let height = outline.bounds.height
        guard height > 0, panelFrame.height > 0 else { return }

        let range = Self.outlineOpacityRange
        let top = Self.outlineSteps.map { step in
            (location: (panelFrame.minY + step.location * corners.topRadius) / height, amount: step.amount)
        }
        let bottom = Self.outlineSteps.reversed().map { step in
            (location: (panelFrame.maxY - step.location * corners.bottomRadius) / height, amount: step.amount)
        }
        let stops = top + bottom

        outline.startPoint = CGPoint(x: 0.5, y: 0)
        outline.endPoint = CGPoint(x: 0.5, y: 1)
        outline.locations = stops.map { NSNumber(value: Double($0.location)) }
        outline.colors = stops.map { stop in
            let opacity = range.lowerBound + (range.upperBound - range.lowerBound) * stop.amount
            return UIColor.black.withAlphaComponent(opacity).cgColor
        }
    }
}
