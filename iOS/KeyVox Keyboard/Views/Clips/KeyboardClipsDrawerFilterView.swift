import KeyVoxClips
import UIKit

/// The close, Scratch, and mode controls stay on the microphone side. Only options scroll.
final class KeyboardClipsDrawerFilterView: UIView, UIScrollViewDelegate {
    enum Mode { case colors, shapes }
    enum Action: Hashable {
        case color(ClipColor)
        case shape(ClipShape)
        case scratch
        case switchMode
        case close
    }

    private static let symbolSize: CGFloat = 20
    private static let closeSymbolSize: CGFloat = 18
    private static let assetSide: CGFloat = 23.5

    var onAction: ((Action) -> Void)?
    private let modeButton = KeyboardClipsDrawerFilterButton()
    private let scratchButton = KeyboardClipsDrawerFilterButton()
    private let closeButton = KeyboardClipsDrawerFilterButton()
    private let track = UIScrollView()
    private let maskLayer = CAGradientLayer()
    private var fadedEdges: (left: Bool, right: Bool)?
    private var row: KeyboardClipsDrawerFilterLayout.Row?
    private var options: [KeyboardClipsDrawerFilterButton] = []
    private var actions: [Action] = []
    /// Read when the row is rebuilt, so a pick made on this page never moves the row.
    private var pickedIndex: Int?
    private var shownMode: Mode?
    /// Set when the choices change, and run when the rebuilt row is laid out.
    private var slide: KeyboardClipsDrawerFilterSlide?
    private var scale: CGFloat = 1
    private var controlsOnRight = true
    private var hasScratch = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        track.showsHorizontalScrollIndicator = false
        track.contentInsetAdjustmentBehavior = .never
        track.semanticContentAttribute = .forceLeftToRight
        track.delegate = self
        maskLayer.startPoint = CGPoint(x: 0, y: 0.5)
        maskLayer.endPoint = CGPoint(x: 1, y: 0.5)
        track.layer.mask = maskLayer
        addSubview(track)
        addSubview(modeButton)
        addSubview(scratchButton)
        addSubview(closeButton)
        bind(modeButton, to: .switchMode)
        bind(scratchButton, to: .scratch)
        bind(closeButton, to: .close)
        scratchButton.accessibilityLabel = KeyboardClipsDrawerFilterCopy.scratch
        closeButton.accessibilityLabel = KeyboardClipsDrawerFilterCopy.clear
        closeButton.symbol("xmark", size: Self.closeSymbolSize, color: KeyboardStyle.secondaryLabelColor)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(scale: CGFloat, controlsOnRight: Bool) {
        guard self.scale != scale || self.controlsOnRight != controlsOnRight else { return }
        self.scale = scale
        self.controlsOnRight = controlsOnRight
        setNeedsLayout()
    }

    /// `scratch` is whether only Scratch shows, or nil for a drawer without a Scratch tile, which
    /// leaves out the Scratch control.
    func show(_ mode: Mode, filter: ClipFilter, scratch: Bool?, choices: ClipFilterOptions) {
        let next = mode == .colors
            ? choices.colors(for: filter).map(Action.color)
            : choices.shapes(for: filter).map(Action.shape)
        if actions != next {
            // Only a picker that stays in view carries its options; a switch redraws the row.
            let slides = mode == shownMode && !isHidden && window != nil
                && !UIAccessibility.isReduceMotionEnabled
            var kept: [Action: KeyboardClipsDrawerFilterButton] = [:]
            if slides {
                for (action, button) in zip(actions, options) where next.contains(action) {
                    kept[action] = button
                }
            }
            let departing = options.filter { button in !kept.values.contains(button) }
            slide?.cancel()
            slide = slides
                ? KeyboardClipsDrawerFilterSlide(keeping: Array(kept.values), departing: departing, in: track)
                : nil
            if !slides { departing.forEach { $0.removeFromSuperview() } }
            actions = next
            row = nil
            options = actions.map { action in
                if let button = kept[action] { return button }
                let button = KeyboardClipsDrawerFilterButton()
                bind(button, to: action)
                track.addSubview(button)
                return button
            }
        }
        hasScratch = scratch != nil
        scratchButton.isHidden = !hasScratch
        accessibilityElements = options + [modeButton] + (hasScratch ? [scratchButton] : []) + [closeButton]
        shownMode = mode
        pickedIndex = actions.firstIndex { action in
            switch action {
            case let .color(color): color == filter.color
            case let .shape(shape): shape == filter.shape
            case .scratch, .switchMode, .close: false
            }
        }
        let gray = KeyboardStyle.secondaryLabelColor
        if let scratch {
            scratchButton.asset(
                scratch ? "keyvox-scratch-mark" : "keyvox-scratch-mark-outline",
                side: Self.assetSide,
                color: scratch ? KeyboardStyle.clipFilterSelectionColor : gray,
                selected: scratch
            )
        }
        if mode == .colors {
            modeButton.accessibilityLabel = KeyboardClipsDrawerFilterCopy.shapes
            modeButton.accessibilityValue = filter.shape.map(ClipLookCopy.name(of:))
            if let shape = filter.shape {
                modeButton.asset(
                    shape.assetName(filled: false),
                    side: Self.assetSide,
                    color: filter.color?.systemColor ?? gray,
                    selected: false
                )
            } else {
                modeButton.symbol("square.on.circle", size: Self.symbolSize, color: gray)
            }
        } else {
            modeButton.accessibilityLabel = KeyboardClipsDrawerFilterCopy.colors
            modeButton.accessibilityValue = filter.color.map(ClipLookCopy.name(of:))
            modeButton.symbol("paintpalette", size: Self.symbolSize, color: gray)
        }
        for (action, button) in zip(actions, options) {
            switch action {
            case let .color(color):
                button.accessibilityLabel = ClipLookCopy.name(of: color)
                button.swatch(color.systemColor, selected: color == filter.color)
            case let .shape(shape):
                let selected = shape == filter.shape
                button.accessibilityLabel = ClipLookCopy.name(of: shape)
                button.asset(
                    shape.assetName(filled: selected),
                    side: Self.assetSide,
                    color: filter.color?.systemColor ?? (selected ? KeyboardStyle.clipFilterSelectionColor : gray),
                    selected: selected
                )
            case .scratch, .switchMode, .close:
                break
            }
        }
        setNeedsLayout()
    }

    private func bind(_ button: UIControl, to action: Action) {
        button.addAction(UIAction { [weak self] _ in self?.onAction?(action) }, for: .touchUpInside)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let geometry = KeyboardClipsDrawerFilterLayout.Row(
            size: bounds.size, scale: scale, count: options.count, controlsOnRight: controlsOnRight,
            hasScratch: hasScratch
        )
        guard row != geometry else { return }
        row = geometry
        modeButton.frame = geometry.toggle
        scratchButton.frame = geometry.scratch ?? .zero
        closeButton.frame = geometry.close
        track.frame = geometry.options
        track.contentSize = CGSize(width: geometry.contentWidth, height: bounds.height)
        track.contentOffset = CGPoint(x: geometry.offset(showing: pickedIndex), y: 0)
        for (index, button) in options.enumerated() {
            button.frame = geometry.option(at: index)
        }
        (options + [modeButton, scratchButton, closeButton]).forEach { $0.scale = scale }
        slide?.run(options: options, in: track)
        slide = nil
        fadedEdges = nil
        maskLayer.removeAllAnimations()
        scrollViewDidScroll(track)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard let row, track.bounds.width > 0 else { return }
        let fade = row.fade / track.bounds.width
        let edges = (left: track.bounds.minX > 0.5, right: track.bounds.maxX < track.contentSize.width - 0.5)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        maskLayer.frame = track.bounds
        maskLayer.locations = [0, NSNumber(value: fade), NSNumber(value: 1 - fade), 1]
        if fadedEdges?.left != edges.left || fadedEdges?.right != edges.right {
            let colors = [edges.left ? UIColor.clear : .black, .black, .black, edges.right ? .clear : .black].map(\.cgColor)
            if fadedEdges != nil, !UIAccessibility.isReduceMotionEnabled {
                let transition = CABasicAnimation(keyPath: "colors")
                transition.fromValue = maskLayer.presentation()?.colors ?? maskLayer.colors
                transition.toValue = colors
                transition.duration = KeyboardClipsDrawerLayout.fadeDuration
                transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                maskLayer.add(transition, forKey: "colors")
            }
            fadedEdges = edges
            maskLayer.colors = colors
        }
        CATransaction.commit()
    }
}
