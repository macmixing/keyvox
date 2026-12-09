import KeyVoxClips
import UIKit

/// The keyboard's Clips drawer, shown beneath the keys, in their place: the starred clips in the
/// user's order, then Scratch, always last, in one column that scrolls and fades out at an edge
/// where more of it continues. A tap on a tile shows the tile's held-down look for a moment and
/// then asks for its text to be inserted, and a long press and a drag moves a starred clip among
/// the starred ones
/// (`KeyboardClipsDrawerView+Reorder`); a held tile whose text is cut off grows to show more of it
/// (`KeyboardClipsDrawerView+Grow`). With no starred clips it shows Scratch and a line that
/// says how clips get here.
final class KeyboardClipsDrawerView: UIView {
    /// Lets a drag that starts on a tile scroll the list; a scroll view otherwise leaves a touch
    /// that began on a control with the control.
    private final class ScrollView: UIScrollView {
        override func touchesShouldCancel(in view: UIView) -> Bool {
            true
        }
    }

    /// A starred clip held up over the list while it is dragged to a new place.
    struct Lift {
        /// The clip's place among the starred clips when it was lifted.
        let index: Int
        /// Where the finger was, down the list, when the clip lifted.
        let startY: CGFloat
        /// Where the clip would land if it were let go now.
        var destination: Int
        /// Where the finger touched down, down the drawer.
        let startFingerY: CGFloat
        /// Where the finger is, down the drawer.
        var fingerY: CGFloat
    }

    /// Called with a tapped tile's text, exactly as saved.
    var onInsert: ((String) -> Void)?
    /// Called with the starred clips' identifiers in their new order, once one was moved.
    var onReorder: (([UUID]) -> Void)?
    /// Called each time the place a lifted clip would land on changes.
    var onReorderStep: (() -> Void)?

    /// How tall a tile is: as tall as a key.
    var tileHeight: CGFloat = KeyboardStyle.keyHeight {
        didSet {
            guard tileHeight != oldValue else { return }
            setNeedsLayout()
        }
    }

    /// How much the tiles' contents shrink from their usual size, below 1 under Display Zoom.
    var sizeScale: CGFloat = 1 {
        didSet {
            guard sizeScale != oldValue else { return }
            (clipTiles + [scratchTile].compactMap { $0 }).forEach { $0.sizeScale = sizeScale }
            emptyLabel.font = KeyboardTypography.font(ClipRowLook.textSize * sizeScale, variant: .light)
            setNeedsLayout()
        }
    }

    let scrollView: UIScrollView = ScrollView()
    /// The starred clips' tiles, in the user's order.
    var clipTiles: [KeyboardClipsDrawerTileView] = []
    private(set) var scratchTile: KeyboardClipsDrawerTileView?
    var lift: Lift?
    /// Scrolls the list while a lifted clip is held past its top or bottom.
    lazy var liftAutoscroll = KeyboardClipsDrawerAutoscroll { [weak self] duration in
        self?.scrollLift(by: duration)
    }
    /// The held tile that has grown to show more of its text.
    weak var grownTile: KeyboardClipsDrawerTileView?
    /// The tap whose tile shows its held-down look before its text is asked for.
    private var pendingTap: DispatchWorkItem?
    private let fadeView = UIView()
    private let fadeMask = CAGradientLayer()
    /// The edges the list fades out at, or nil until it is laid out for what it now shows.
    private var fadedEdges: (above: Bool, below: Bool)?
    private let emptyLabel = UILabel()

    var layout: KeyboardClipsDrawerLayout {
        KeyboardClipsDrawerLayout(
            width: bounds.width,
            tileHeight: tileHeight,
            spacing: KeyboardStyle.keySpacing * sizeScale,
            sideRoom: superview.map { min(frame.minX, $0.bounds.width - frame.maxX) } ?? 0
        )
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureView()
        configureReorder()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Shows `snapshot`'s starred clips and Scratch from the top, the user's words in `font`.
    func show(_ snapshot: StarredClipsSnapshot, font: PageFont) {
        clear()
        let textFont: (CGFloat) -> UIFont = { size in
            font.uiFont(size: size) { KeyboardTypography.font($0, variant: .light) }
        }
        clipTiles = snapshot.clips.map { clip in
            makeTile(
                KeyboardClipsDrawerTileView.Model(
                    clipID: clip.id,
                    icon: .symbol(clip.shape.symbolName),
                    color: clip.color,
                    name: nil,
                    text: clip.text
                ),
                textFont: textFont
            )
        }
        scratchTile = makeTile(
            KeyboardClipsDrawerTileView.Model(
                clipID: nil,
                icon: .asset("keyvox-scratch-mark"),
                color: nil,
                name: KeyboardClipsCopy.scratch,
                text: snapshot.scratchText
            ),
            textFont: textFont
        )
        emptyLabel.isHidden = clipTiles.isEmpty == false
        scrollView.contentOffset = .zero
        setNeedsLayout()
    }

    /// Lets go of everything the drawer shows.
    func clear() {
        endTapFlash()
        endGrow()
        endReorder()
        (clipTiles + [scratchTile].compactMap { $0 }).forEach { $0.removeFromSuperview() }
        clipTiles = []
        scratchTile = nil
        emptyLabel.isHidden = true
        fadedEdges = nil
        fadeMask.removeAnimation(forKey: Self.fadeAnimationKey)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fadeView.frame = bounds
        scrollView.frame = bounds
        guard lift == nil, grownTile == nil else { return }
        layoutTiles()
        updateFade()
    }

    /// Puts every tile in its place: the starred clips in their order, then Scratch, and the
    /// empty line in the room under Scratch.
    func layoutTiles() {
        let layout = layout
        (clipTiles + [scratchTile].compactMap { $0 }).forEach { $0.rowHeight = layout.tileHeight }
        for (index, tile) in clipTiles.enumerated() {
            place(tile, in: layout.frame(at: index))
        }
        let scratchFrame = layout.frame(at: clipTiles.count)
        scratchTile.map { place($0, in: scratchFrame) }
        scrollView.contentSize = CGSize(
            width: bounds.width,
            height: layout.contentHeight(tileCount: clipTiles.count + (scratchTile == nil ? 0 : 1))
        )
        emptyLabel.frame = CGRect(
            x: 0,
            y: scratchFrame.maxY,
            width: bounds.width,
            height: max(bounds.height - scratchFrame.maxY - KeyboardClipsDrawerLayout.edgeInset, 0)
        )
    }

    /// Puts `tile` in `frame` whether or not it is drawn larger while lifted.
    func place(_ tile: UIView, in frame: CGRect) {
        tile.bounds = CGRect(origin: .zero, size: frame.size)
        tile.center = CGPoint(x: frame.midX, y: frame.midY)
    }

    private func makeTile(
        _ model: KeyboardClipsDrawerTileView.Model,
        textFont: @escaping (CGFloat) -> UIFont
    ) -> KeyboardClipsDrawerTileView {
        let tile = KeyboardClipsDrawerTileView(model: model, textFont: textFont)
        tile.sizeScale = sizeScale
        tile.addTarget(self, action: #selector(handleTileTap(_:)), for: .touchUpInside)
        scrollView.addSubview(tile)
        return tile
    }

    /// How long a tapped tile shows its held-down look before its text is asked for, so a quick
    /// tap is seen to land.
    private static let tapFlashDuration: TimeInterval = 0.1

    /// Shows the tapped tile's held-down look for a moment, the list taking no other touch, then
    /// asks for its text.
    @objc
    private func handleTileTap(_ tile: KeyboardClipsDrawerTileView) {
        guard pendingTap == nil else { return }
        tile.showsPress = true
        scrollView.isUserInteractionEnabled = false
        let tap = DispatchWorkItem { [weak self, weak tile] in
            guard let self, let tile else { return }
            self.endTapFlash()
            self.onInsert?(tile.model.text)
        }
        pendingTap = tap
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.tapFlashDuration, execute: tap)
    }

    /// Ends a tap's flash; a tap whose text was not asked for yet is dropped.
    private func endTapFlash() {
        guard let pendingTap else { return }
        pendingTap.cancel()
        self.pendingTap = nil
        scrollView.isUserInteractionEnabled = true
        (clipTiles + [scratchTile].compactMap { $0 }).forEach { $0.showsPress = false }
    }

    private func configureView() {
        translatesAutoresizingMaskIntoConstraints = false
        // Takes touches between the tiles too, so a drag from there scrolls the list.
        backgroundColor = KeyboardStyle.touchableClearColor

        fadeMask.colors = Array(repeating: UIColor.black.cgColor, count: 4)
        fadeView.layer.mask = fadeMask
        addSubview(fadeView)

        scrollView.alwaysBounceVertical = true
        // The fade's mask ends the list at the drawer's top and bottom; a lifted tile shows whole
        // past its sides.
        scrollView.clipsToBounds = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        fadeView.addSubview(scrollView)

        emptyLabel.text = KeyboardClipsCopy.emptyDrawer
        emptyLabel.font = KeyboardTypography.font(ClipRowLook.textSize, variant: .light)
        emptyLabel.textColor = KeyboardStyle.secondaryLabelColor
        emptyLabel.textAlignment = .center
        emptyLabel.adjustsFontSizeToFitWidth = true
        emptyLabel.minimumScaleFactor = 0.7
        emptyLabel.isHidden = true
        scrollView.addSubview(emptyLabel)
    }

    private static let fadeAnimationKey = "KeyboardClipsDrawerFade"

    /// The part of the list that shows whole, from its top to its bottom, down the list: inside
    /// the drawer and clear of an edge the list fades out at.
    var wholeRange: ClosedRange<CGFloat> {
        let top = scrollView.contentOffset.y
            + (fadedEdges?.above == true ? KeyboardClipsDrawerLayout.fadeLength : KeyboardClipsDrawerLayout.edgeInset)
        let bottom = scrollView.contentOffset.y + bounds.height
            - (fadedEdges?.below == true ? KeyboardClipsDrawerLayout.fadeLength : KeyboardClipsDrawerLayout.edgeInset)
        return top...max(top, bottom)
    }

    /// Fades the list out toward an edge that more of it continues past, and shows it whole at an
    /// edge it ends at. The fade at an edge eases in as the list scrolls away from that edge and
    /// out as it reaches it; a list that was just shown has its fades from the start.
    private func updateFade() {
        let fade = bounds.height > 0 ? KeyboardClipsDrawerLayout.fadeLength / bounds.height : 0
        let edges = (
            above: scrollView.contentOffset.y > 0.5,
            below: scrollView.contentOffset.y < scrollView.contentSize.height - bounds.height - 0.5
        )
        let colors = [
            edges.above ? UIColor.clear : UIColor.black,
            UIColor.black,
            UIColor.black,
            edges.below ? UIColor.clear : UIColor.black,
        ].map(\.cgColor)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = bounds.insetBy(dx: -max(layout.sideRoom, 0), dy: 0)
        fadeMask.locations = [0, NSNumber(value: fade), NSNumber(value: 1 - fade), 1]
        if let fadedEdges, fadedEdges != edges {
            let change = CABasicAnimation(keyPath: "colors")
            // From how the fades look now, so a change that comes while another plays carries on.
            change.fromValue = fadeMask.presentation()?.colors ?? fadeMask.colors
            change.toValue = colors
            change.duration = KeyboardClipsDrawerLayout.fadeDuration
            change.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            fadeMask.add(change, forKey: Self.fadeAnimationKey)
        }
        fadedEdges = edges
        fadeMask.colors = colors
        CATransaction.commit()
    }
}

extension KeyboardClipsDrawerView: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateFade()
    }
}
