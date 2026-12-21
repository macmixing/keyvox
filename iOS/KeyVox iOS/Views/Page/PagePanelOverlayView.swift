import SwiftUI
import UIKit

/// The layer a page's panel, the look panel or a drawer, is shown on. It covers the page, sets the
/// panel where its `placement` puts it beside the toolbar's buttons, never past a slim margin above
/// the keyboard while it is up, and draws the panel over a soft shadow and a thin dark edge. A
/// touch outside the panel (`outsideDismissal`), or the VoiceOver escape gesture, calls
/// `onDismissRequest`.
final class PagePanelOverlayView: UIView {
    /// What a panel's placement is worked out from, all in this layer's space.
    struct Surroundings {
        let bounds: CGRect
        let safeAreaInsets: UIEdgeInsets
        /// Where the toolbar's buttons the panel sits beside are.
        let buttons: CGRect
        /// Whether the toolbar's buttons are in a row or a column.
        let buttonAxis: Axis
        /// The keyboard's top edge, which is the bottom of `bounds` while the keyboard is down.
        let keyboardTop: CGFloat
        /// The size the panel's content fits in.
        let contentSize: CGSize
    }

    /// Which touch outside the panel closes it.
    enum OutsideDismissal {
        /// A tap.
        case tap
        /// Any touch, as soon as it starts, as a tap outside a popover does.
        case touch
    }

    /// The view `buttonsRect` is in.
    weak var sourceView: UIView?
    /// Where the toolbar's buttons beside the panel are, in `sourceView`'s space.
    var buttonsRect: CGRect = .zero
    /// Whether the toolbar's buttons are in a row or a column.
    var buttonAxis: Axis = .horizontal
    var placement: (Surroundings) -> CGRect = { _ in .zero }
    var onDismissRequest: (() -> Void)?
    /// The panel, which is drawn over its shadow and edge.
    let panelView = PanelView()

    private weak var content: PageLookPanelHostingController?
    private let corners: PagePanelCorners
    private let backgroundView: PageLookPanelBackgroundView
    /// Lies where the panel does and is never scaled as the panel opens and closes, so the system
    /// can work out on it how round the panel's bottom corners are to follow the screen's.
    private let cornerGuideView = UIView()
    private let outsideDismissal: OutsideDismissal
    private var topConstraint: NSLayoutConstraint?
    private var leftConstraint: NSLayoutConstraint?
    private var widthConstraint: NSLayoutConstraint?
    private var bottomConstraint: NSLayoutConstraint?

    /// With `followsScreenCorners`, the panel's bottom corners are as round as the screen's are
    /// around them, and never less round than its top ones.
    init(
        content: PageLookPanelHostingController,
        corners: PagePanelCorners,
        followsScreenCorners: Bool,
        outsideDismissal: OutsideDismissal
    ) {
        self.content = content
        self.corners = corners
        backgroundView = PageLookPanelBackgroundView(corners: corners)
        self.outsideDismissal = outsideDismissal
        super.init(frame: .zero)

        let outsideView = UIView(frame: bounds)
        outsideView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        outsideView.addGestureRecognizer(outsideGestureRecognizer())
        addSubview(outsideView)

        for view in [backgroundView, content.view!] {
            view.frame = panelView.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            panelView.addSubview(view)
        }
        accessibilityViewIsModal = true
        panelView.onEscape = { [weak self] in self?.onDismissRequest?() }
        panelView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panelView)

        // The keyboard's top edge is the bottom of this layer while the keyboard is down.
        keyboardLayoutGuide.usesBottomSafeArea = false
        let top = panelView.topAnchor.constraint(equalTo: topAnchor)
        let left = panelView.leftAnchor.constraint(equalTo: leftAnchor)
        let width = panelView.widthAnchor.constraint(equalToConstant: 0)
        let bottom = panelView.bottomAnchor.constraint(equalTo: topAnchor)
        bottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            top,
            left,
            width,
            bottom,
            panelView.bottomAnchor.constraint(
                lessThanOrEqualTo: keyboardLayoutGuide.topAnchor,
                constant: -PageLayout.panelMargin
            ),
        ])
        if #available(iOS 26, *), followsScreenCorners {
            addCornerGuide()
        }
        topConstraint = top
        leftConstraint = left
        widthConstraint = width
        bottomConstraint = bottom
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        place()
        super.layoutSubviews()
        if #available(iOS 26, *), cornerGuideView.superview != nil {
            followScreenCorners()
        }
    }

    /// Moves VoiceOver into the panel as it opens, once its content is in place.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil else { return }
            UIAccessibility.post(notification: .screenChanged, argument: self.panelView)
        }
    }

    private func place() {
        guard let sourceView else { return }
        let contentSize = content?.sizeThatFits(in: bounds.size) ?? .zero
        let frame = placement(
            Surroundings(
                bounds: bounds,
                safeAreaInsets: safeAreaInsets,
                buttons: sourceView.convert(buttonsRect, to: self),
                buttonAxis: buttonAxis,
                keyboardTop: keyboardLayoutGuide.layoutFrame.minY,
                contentSize: contentSize
            )
        )
        topConstraint?.constant = frame.minY
        leftConstraint?.constant = frame.minX
        widthConstraint?.constant = frame.width
        bottomConstraint?.constant = frame.maxY
    }

    @available(iOS 26, *)
    private func addCornerGuide() {
        cornerGuideView.isUserInteractionEnabled = false
        cornerGuideView.cornerConfiguration = .uniformEdges(
            topRadius: .fixed(corners.topRadius),
            bottomRadius: .containerConcentric(minimum: corners.topRadius)
        )
        cornerGuideView.translatesAutoresizingMaskIntoConstraints = false
        insertSubview(cornerGuideView, belowSubview: panelView)
        NSLayoutConstraint.activate([
            cornerGuideView.topAnchor.constraint(equalTo: panelView.topAnchor),
            cornerGuideView.leftAnchor.constraint(equalTo: panelView.leftAnchor),
            cornerGuideView.rightAnchor.constraint(equalTo: panelView.rightAnchor),
            cornerGuideView.bottomAnchor.constraint(equalTo: panelView.bottomAnchor),
        ])
    }

    /// Read while this layer lays itself out, which the system repeats when the radius changes.
    @available(iOS 26, *)
    private func followScreenCorners() {
        let radius = cornerGuideView.effectiveRadius(corner: [.bottomLeft, .bottomRight])
        guard radius != corners.bottomRadius else { return }
        corners.bottomRadius = radius
        backgroundView.setNeedsLayout()
    }

    private func outsideGestureRecognizer() -> UIGestureRecognizer {
        switch outsideDismissal {
        case .tap:
            return UITapGestureRecognizer(target: self, action: #selector(requestDismiss))
        case .touch:
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(touchedOutside(_:)))
            recognizer.minimumPressDuration = 0
            return recognizer
        }
    }

    @objc private func touchedOutside(_ recognizer: UIGestureRecognizer) {
        guard recognizer.state == .began else { return }
        requestDismiss()
    }

    @objc private func requestDismiss() {
        onDismissRequest?()
    }

    /// The panel's own view, which closes it on the VoiceOver escape gesture.
    final class PanelView: UIView {
        var onEscape: (() -> Void)?

        override func accessibilityPerformEscape() -> Bool {
            onEscape?()
            return true
        }
    }
}
