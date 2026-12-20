import KeyVoxClips
import UIKit

/// A Clips drawer's tiles, drawn as keys, shown by the keyboard's Clips drawer and the app's alike:
/// runs of tiles one under another (`Content.Section`), in two columns where the screen is wide
/// enough (`ClipGridColumns`) and one otherwise (`KeyboardClipsDrawerLayout`), that scroll and fade
/// out at an edge where more of them continues. The keyboard shows the starred clips and then
/// Scratch; the app shows the starred clips and then the others, with a line between them. A tap
/// on a tile shows the tile's held-down look for a moment and then hands its clip over; a long
/// press and a drag moves a clip of the run that reorders (`KeyboardClipsDrawerView+Reorder`); a
/// held tile whose text is cut off grows to show more of it (`KeyboardClipsDrawerView+Grow`); and
/// in the app a swipe on a clip shows Delete (`KeyboardClipsDrawerView+Swipe`). With nothing in the
/// run that reorders, the keyboard shows a line under its tiles that says how clips get there.
final class KeyboardClipsDrawerView: UIView {
    /// Lets a drag that starts on a tile scroll the list; a scroll view otherwise leaves a touch
    /// that began on a control with the control.
    private final class ScrollView: UIScrollView {
        override func touchesShouldCancel(in view: UIView) -> Bool {
            true
        }
    }

    /// What the drawer shows.
    struct Content: Equatable {
        /// A run of tiles that starts on a row of its own.
        struct Section: Equatable {
            var tiles: [KeyboardClipsDrawerTileView.Model]
            /// Whether its first tile has a row of its own when there are two columns.
            var leadsFullWidth: Bool
            /// Whether a long press and a drag move its tiles among themselves.
            var isReorderable: Bool
        }

        var sections: [Section] = []
    }

    /// Which tile is which from one showing to the next: its run and its clip.
    struct TileKey: Hashable {
        let section: Int
        let clipID: UUID?
    }

    /// A tile held up over the list while it is dragged to a new place.
    struct Lift {
        /// The tile's place in its run when it was lifted.
        let index: Int
        /// Where the finger was, in the list, when the tile lifted.
        let startPoint: CGPoint
        /// Where the tile's middle was, in the list, when it lifted.
        let startCenter: CGPoint
        /// Where the tile would land if it were let go now.
        var destination: Int
        /// Where the finger touched down, in the drawer.
        let startFinger: CGPoint
        /// Where the finger is, in the drawer.
        var finger: CGPoint
    }

    /// A clip slid aside to show the swipe action, by how far.
    struct Swipe {
        let clipID: UUID
        /// How far the tile has slid toward its leading side.
        var reveal: CGFloat
    }

    /// Called with a tapped tile's clip.
    var onTap: ((KeyboardClipsDrawerTileView.Model) -> Void)?
    /// Called with a moved tile's place in the starred order (`Model.orderID`) and its new place
    /// in its run, once it was let go there.
    var onMove: ((UUID, Int) -> Void)?
    /// Called each time the place a lifted clip would land on changes.
    var onReorderStep: (() -> Void)?
    /// Called when a clip is lifted and when it is put down.
    var onReorderingChange: ((Bool) -> Void)?
    /// Called with a clip whose star was tapped.
    var onToggleStar: ((UUID) -> Void)?
    /// The titles VoiceOver gives starring and unstarring a clip that shows its star.
    var starActionTitles: (star: String, unstar: String)?
    /// What a swipe on a clip shows; nil where a swipe does nothing.
    var swipeAction: SwipeAction? {
        didSet { configureSwipe() }
    }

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
            allTiles.forEach { $0.sizeScale = sizeScale }
            emptyLabel.font = KeyboardTypography.font(ClipRowLook.textSize * sizeScale, variant: .light)
            setNeedsLayout()
        }
    }

    /// The room between each side of the drawer and its tiles.
    var horizontalInset: CGFloat = 0 {
        didSet { setNeedsLayout() }
    }

    /// The room between the last row of one run and the first row of the next; nil for the room
    /// between two rows.
    var sectionSpacing: CGFloat? {
        didSet { setNeedsLayout() }
    }

    /// The color of the line between two runs; nil for none.
    var dividerColor: UIColor? {
        didSet {
            dividerView.backgroundColor = dividerColor
            setNeedsLayout()
        }
    }

    /// What the tiles are drawn on when that is not the keyboard's own backdrop
    /// (`KeyboardClipsDrawerTileView.backdropColor`).
    var tileBackdropColor: UIColor? {
        didSet { allTiles.forEach { $0.backdropColor = tileBackdropColor } }
    }

    /// The line shown under the tiles while the run that reorders is empty; nil for none.
    var emptyText: String? {
        didSet { updateEmptyLabelText() }
    }

    /// The line shown in the empty line's place while the run that reorders has no clips even
    /// with no filter chosen; nil for the empty line itself.
    var noClipsText: String? {
        didSet { updateEmptyLabelText() }
    }

    let scrollView: UIScrollView = ScrollView()
    /// Complete models in saved order. Only the displayed projection owns tile views.
    private(set) var source = Content()
    var filterOptions = ClipFilterOptions([])
    var filters = Filters()
    var pendingFilters: Filters?
    var toolbarLayout = KeyboardToolbarLayout.default {
        didSet {
            if toolbarLayout != oldValue { setNeedsLayout() }
        }
    }
    var filterBar: KeyboardClipsDrawerFilterView?
    let filterFlip = KeyboardKeyFlipTransition()
    /// What the drawer shows now, in the order it shows it.
    var content = Content()
    /// Each run's tiles, in their order.
    var tiles: [[KeyboardClipsDrawerTileView]] = []
    var lift: Lift?
    /// Scrolls the list while a lifted clip is held past its top or bottom.
    lazy var liftAutoscroll = KeyboardClipsDrawerAutoscroll { [weak self] duration in
        self?.scrollLift(by: duration)
    }
    /// The held tile that has grown to show more of its text.
    weak var grownTile: KeyboardClipsDrawerTileView?
    /// The tile the tiles under it are cut away for while it grows, is grown, and shrinks back, and
    /// what cuts them away each frame (`KeyboardClipsDrawerView+Grow`).
    var coveringTile: KeyboardClipsDrawerTileView?
    var coverLink: CADisplayLink?
    var swipe: Swipe?
    lazy var swipeRecognizer = UIPanGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
    lazy var swipeActionButton = UIButton(type: .custom)
    let dividerView = UIView()
    private var font: PageFont?
    /// What came to be shown while a tile was held, shown once it is let go.
    private var pendingContent: (content: Content, font: PageFont, animated: Bool)?
    /// The tap whose tile shows its held-down look before its clip is handed over.
    private var pendingTap: DispatchWorkItem?
    let fadeView = UIView()
    private let fadeMask = CAGradientLayer()
    /// The edges the list fades out at, or nil until it is laid out for what it now shows.
    private var fadedEdges: (above: Bool, below: Bool)?
    private let emptyLabel = UILabel()
    /// Counts the filter flips that showed or hid the empty line, so a fade from an earlier one
    /// leaves it alone.
    private var emptyLabelFlips = 0

    var allTiles: [KeyboardClipsDrawerTileView] {
        tiles.flatMap { $0 }
    }

    /// The run whose tiles a long press and a drag move.
    var reorderableSection: Int? {
        content.sections.firstIndex(where: \.isReorderable)
    }

    /// The clips and Scratch of the run that reorders, in their order (`StarredClipOrder`).
    var reorderableClipIDs: [UUID] {
        reorderableSection.map { tiles[$0].map(\.model.orderID) } ?? []
    }

    var tileSpacing: CGFloat { KeyboardStyle.keySpacing * sizeScale }

    var layout: KeyboardClipsDrawerLayout {
        // The screen's width, which every Clips drawer on it goes by, so a clip sits in the same
        // place in all of them.
        let screenWidth = window?.bounds.width ?? bounds.width
        return KeyboardClipsDrawerLayout(
            width: max(bounds.width - 2 * horizontalInset, 0),
            tileHeight: tileHeight,
            spacing: tileSpacing,
            sectionSpacing: sectionSpacing ?? tileSpacing,
            sideRoom: horizontalInset + (superview.map { min(frame.minX, $0.bounds.width - frame.maxX) } ?? 0),
            columns: ClipGridColumns.count(forScreenWidth: Double(screenWidth)),
            isRightToLeft: effectiveUserInterfaceLayoutDirection == .rightToLeft,
            sections: content.layoutSections(filtered: filters.isActive)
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

    /// Shows `content`, the user's words in `font`. Shown at once, it starts from the top; shown
    /// `animated`, the tiles that stay ease to their new places while the ones that come and go
    /// fade, a clip that moves between runs keeps its tile and slides over the others to its new
    /// place, and a change that comes while a tile is held waits until it is let go.
    func show(_ newSource: Content, font: PageFont, animated: Bool) {
        if animated, newSource == source, font == self.font {
            pendingContent = nil
            return
        }
        guard lift == nil, grownTile == nil else {
            pendingContent = (newSource, font, animated)
            return
        }

        let queued = pendingFilters
        pendingFilters = nil
        filterFlip.finish()
        pendingFilters = queued
        source = newSource
        reconcileFilters()
        let content = source.filtered(by: filters)
        defer { applyPendingFilters() }
        guard animated, font == self.font, !tiles.isEmpty else {
            endTapFlash()
            closeSwipe(animated: false)
            allTiles.forEach { $0.removeFromSuperview() }
            self.font = font
            self.content = content
            tiles = content.sections.map { $0.tiles.map(makeTile) }
            updateEmptyLabel()
            scrollView.contentOffset = .zero
            setNeedsLayout()
            return
        }
        guard content != self.content else { return }

        var leaving: [TileKey: KeyboardClipsDrawerTileView] = [:]
        for (section, sectionTiles) in tiles.enumerated() {
            for tile in sectionTiles {
                leaving[TileKey(section: section, clipID: tile.model.clipID)] = tile
            }
        }
        var arriving: [KeyboardClipsDrawerTileView] = []
        var moving: [KeyboardClipsDrawerTileView] = []
        tiles = content.sections.enumerated().map { section, run in
            run.tiles.map { model in
                let key = TileKey(section: section, clipID: model.clipID)
                if let tile = leaving[key], tile.model == model {
                    leaving[key] = nil
                    return tile
                }
                if let moved = movedTile(for: model, to: section, from: leaving) {
                    let tile = moved.tile
                    leaving[moved.key] = nil
                    tile.setStarred(model.isStarred)
                    model.clipID.map { tile.accessibilityCustomActions = accessibilityActions(for: tile.model, clipID: $0) }
                    moving.append(tile)
                    return tile
                }
                let tile = makeTile(model)
                arriving.append(tile)
                return tile
            }
        }
        self.content = content
        if let swipe, allTiles.contains(where: { $0.model.clipID == swipe.clipID }) == false {
            closeSwipe(animated: false)
        }
        updateEmptyLabel()

        UIView.performWithoutAnimation {
            arriving.forEach { tile in
                tile.alpha = 0
                frame(of: tile).map { place(tile, in: $0) }
            }
            // A clip moving between the starred and unstarred clips slides over the others.
            moving.forEach { scrollView.bringSubviewToFront($0) }
        }
        UIView.animate(
            withDuration: Self.changeDuration,
            delay: 0,
            options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
            animations: {
                self.layoutTiles()
                self.updateFade()
                arriving.forEach { $0.alpha = 1 }
                leaving.values.forEach { $0.alpha = 0 }
            },
            completion: { _ in
                leaving.values.forEach { $0.removeFromSuperview() }
            }
        )
    }

    /// The tile `model`'s clip had in another run, when the clip moved to `section` from it and
    /// only its star changed, as a clip that was starred or unstarred.
    private func movedTile(
        for model: KeyboardClipsDrawerTileView.Model,
        to section: Int,
        from tiles: [TileKey: KeyboardClipsDrawerTileView]
    ) -> (key: TileKey, tile: KeyboardClipsDrawerTileView)? {
        guard let clipID = model.clipID else { return nil }
        return tiles.first { key, tile in
            var restarred = tile.model
            restarred.isStarred = model.isStarred
            return key.clipID == clipID && key.section != section && restarred == model
        }.map { (key: $0.key, tile: $0.value) }
    }

    /// Lets go of everything the drawer shows.
    func clear() {
        pendingContent = nil
        pendingFilters = nil
        filterFlip.finish()
        filters = Filters()
        filterOptions = ClipFilterOptions([])
        filterBar?.removeFromSuperview()
        filterBar = nil
        source = Content()
        endTapFlash()
        endGrow()
        endReorder()
        closeSwipe(animated: false)
        allTiles.forEach { $0.removeFromSuperview() }
        tiles = []
        content = Content()
        font = nil
        emptyLabel.isHidden = true
        fadedEdges = nil
        fadeMask.removeAnimation(forKey: Self.fadeAnimationKey)
    }

    /// Scrolls the list to show the tile of `clipID` in its middle, as far as it scrolls.
    func reveal(_ clipID: UUID) {
        layoutIfNeeded()
        guard let tile = allTiles.first(where: { $0.model.clipID == clipID }) else { return }
        let maximumOffset = max(scrollView.contentSize.height - scrollView.bounds.height, 0)
        scrollView.contentOffset.y = min(max(tile.center.y - scrollView.bounds.height / 2, 0), maximumOffset)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fadeView.frame = layoutFilterBar()
        scrollView.frame = fadeView.bounds.insetBy(dx: horizontalInset, dy: 0)
        guard lift == nil, grownTile == nil else { return }
        layoutTiles()
        updateFade()
    }

    /// Puts every tile in its place, the line between the runs between them, and the empty line
    /// under the last tile.
    func layoutTiles() {
        let layout = layout
        allTiles.forEach { $0.rowHeight = layout.tileHeight }
        for (section, sectionTiles) in tiles.enumerated() {
            for (index, tile) in sectionTiles.enumerated() {
                place(tile, in: layout.frame(section: section, index: index))
            }
        }
        layoutSwipe(layout)
        let contentHeight = layout.contentHeight
        scrollView.contentSize = CGSize(width: layout.width, height: contentHeight)
        let divider = dividerFrame(in: layout)
        dividerView.isHidden = dividerColor == nil || divider == nil
        divider.map { dividerView.frame = $0 }
        let emptyTop = max(contentHeight - KeyboardClipsDrawerLayout.edgeInset, 0)
        emptyLabel.frame = CGRect(
            x: 0,
            y: emptyTop,
            width: layout.width,
            height: max(scrollView.bounds.height - emptyTop - KeyboardClipsDrawerLayout.edgeInset, 0)
        )
    }

    /// Where the line between the runs is in `layout`: before the first run after the first.
    func dividerFrame(in layout: KeyboardClipsDrawerLayout) -> CGRect? {
        layout.sections.indices.dropFirst().lazy
            .compactMap { layout.dividerFrame(before: $0, thickness: 1) }
            .first
    }

    /// Where `tile` rests: its place in its run.
    func frame(of tile: KeyboardClipsDrawerTileView) -> CGRect? {
        for (section, sectionTiles) in tiles.enumerated() {
            if let index = sectionTiles.firstIndex(where: { $0 === tile }) {
                return layout.frame(section: section, index: index)
            }
        }
        return nil
    }

    /// The tile at `point` in the list, by its run and place.
    func tilePlace(at point: CGPoint) -> (section: Int, index: Int)? {
        for (section, sectionTiles) in tiles.enumerated() {
            if let index = sectionTiles.firstIndex(where: { $0.frame.contains(point) }) {
                return (section, index)
            }
        }
        return nil
    }

    /// Puts `tile` in `frame` whether or not it is drawn larger while lifted.
    func place(_ tile: UIView, in frame: CGRect) {
        tile.bounds = CGRect(origin: .zero, size: frame.size)
        tile.center = CGPoint(x: frame.midX, y: frame.midY)
    }

    /// Moves the tile at `index` of `section` to `destination`, in what the drawer shows too.
    func moveTile(in section: Int, from index: Int, to destination: Int) {
        tiles[section].insert(tiles[section].remove(at: index), at: destination)
        content.sections[section].tiles.insert(content.sections[section].tiles.remove(at: index), at: destination)
        source = content
    }

    /// Shows what came to be shown while a tile was held, once nothing is held.
    func showPendingContent() {
        guard lift == nil, grownTile == nil else { return }
        defer { applyPendingFilters() }
        guard let pendingContent else { return }
        self.pendingContent = nil
        show(pendingContent.content, font: pendingContent.font, animated: pendingContent.animated)
    }

    static let changeDuration: TimeInterval = 0.25

    func makeTile(_ model: KeyboardClipsDrawerTileView.Model) -> KeyboardClipsDrawerTileView {
        let textFont: (CGFloat) -> UIFont = { [font] size in
            font.map { $0.uiFont(size: size) { KeyboardTypography.font($0, variant: .light) } }
                ?? KeyboardTypography.font(size, variant: .light)
        }
        let tile = KeyboardClipsDrawerTileView(model: model, textFont: textFont)
        tile.sizeScale = sizeScale
        tile.backdropColor = tileBackdropColor
        tile.addTarget(self, action: #selector(handleTileTap(_:)), for: .touchUpInside)
        if let clipID = model.clipID {
            tile.onToggleStar = { [weak self] in self?.onToggleStar?(clipID) }
            tile.accessibilityCustomActions = accessibilityActions(for: model, clipID: clipID)
        }
        scrollView.addSubview(tile)
        return tile
    }

    func accessibilityActions(
        for model: KeyboardClipsDrawerTileView.Model,
        clipID: UUID
    ) -> [UIAccessibilityCustomAction] {
        var actions: [UIAccessibilityCustomAction] = []
        if let isStarred = model.isStarred, let titles = starActionTitles {
            actions.append(UIAccessibilityCustomAction(name: isStarred ? titles.unstar : titles.star) { [weak self] _ in
                self?.onToggleStar?(clipID)
                return true
            })
        }
        if let swipeAction {
            actions.append(UIAccessibilityCustomAction(name: swipeAction.title) { _ in
                swipeAction.onAction(clipID)
                return true
            })
        }
        if filters.mode == nil, model.look != nil {
            actions.append(UIAccessibilityCustomAction(name: KeyboardClipsDrawerFilterCopy.show) { [weak self] _ in
                self?.revealFilters() ?? false
            })
        }
        return actions
    }

    func updateEmptyLabel() {
        updateEmptyLabelText()
        let reorderableHasClips = reorderableSection.map { content.sections[$0].tiles.contains { $0.clipID != nil } } ?? false
        emptyLabel.isHidden = emptyLabel.text == nil || reorderableHasClips
    }

    /// The empty line reads `noClipsText` while the run that reorders has no clips before any
    /// filter, and `emptyText` while a filter is what leaves it without one.
    private func updateEmptyLabelText() {
        let sourceHasClips = source.sections.contains { $0.isReorderable && $0.tiles.contains { $0.clipID != nil } }
        emptyLabel.text = sourceHasClips ? emptyText : noClipsText ?? emptyText
    }

    /// The empty line's frame in the list, for a filter flip to time its fade-in by.
    var emptyLabelFrame: CGRect { emptyLabel.frame }

    /// Shows or hides the empty line as `updateEmptyLabel()` does, for a filter flip lasting
    /// `duration`. A line that goes away fades out over the flip's first half. A line that comes
    /// stays hidden, and the returned call fades it in over half the flip, starting the given time
    /// after the flip starts; a flip that starts before then, or while it fades in, stops it. With
    /// Reduce Motion, the line fades in or out across the flip's crossfade.
    func updateEmptyLabel(fadingOver duration: TimeInterval, reduceMotion: Bool) -> ((TimeInterval) -> Void)? {
        emptyLabelFlips += 1
        let flip = emptyLabelFlips
        let wasShown = emptyLabel.isHidden == false && emptyLabel.alpha > 0
        let wasSettled = emptyLabel.layer.animationKeys() == nil
        updateEmptyLabel()
        let shows = emptyLabel.isHidden == false
        if shows, !reduceMotion {
            guard !(wasShown && wasSettled) else { return nil }
            emptyLabel.layer.removeAllAnimations()
            emptyLabel.alpha = 0
            return { [weak self] delay in
                guard let self, self.emptyLabelFlips == flip else { return }
                UIView.animate(
                    withDuration: duration / 2,
                    delay: delay,
                    options: [.curveEaseInOut, .allowUserInteraction],
                    animations: { self.emptyLabel.alpha = 1 }
                )
            }
        }
        guard shows != wasShown else {
            if !shows {
                emptyLabel.layer.removeAllAnimations()
                emptyLabel.alpha = 1
            }
            return nil
        }
        emptyLabel.isHidden = false
        if shows, emptyLabel.layer.animationKeys() == nil {
            emptyLabel.alpha = 0
        }
        UIView.animate(
            withDuration: reduceMotion ? KeyboardKeyFlipWave.crossfadeDuration : duration / 2,
            delay: 0,
            options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
            animations: { self.emptyLabel.alpha = shows ? 1 : 0 },
            completion: { _ in
                guard self.emptyLabelFlips == flip, self.emptyLabel.alpha == 0 else { return }
                self.emptyLabel.alpha = 1
                self.updateEmptyLabel()
            }
        )
        return nil
    }

    /// How long a tapped tile shows its held-down look before its clip is handed over, so a quick
    /// tap is seen to land.
    private static let tapFlashDuration: TimeInterval = 0.1

    /// Shows the tapped tile's held-down look for a moment, the list taking no other touch, then
    /// hands its clip over; a tap on a clip slid aside slides it back instead.
    @objc
    private func handleTileTap(_ tile: KeyboardClipsDrawerTileView) {
        guard pendingTap == nil, !filterFlip.isRunning else { return }
        if let swipe, swipe.clipID == tile.model.clipID {
            closeSwipe(animated: true)
            return
        }
        tile.showsPress = true
        scrollView.isUserInteractionEnabled = false
        let tap = DispatchWorkItem { [weak self, weak tile] in
            guard let self, let tile else { return }
            self.endTapFlash()
            self.onTap?(tile.model)
        }
        pendingTap = tap
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.tapFlashDuration, execute: tap)
    }

    /// Ends a tap's flash; a tap whose clip was not handed over yet is dropped.
    func endTapFlash() {
        guard let pendingTap else { return }
        pendingTap.cancel()
        self.pendingTap = nil
        scrollView.isUserInteractionEnabled = true
        allTiles.forEach { $0.showsPress = false }
    }

    private func configureView() {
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

        dividerView.isHidden = true
        dividerView.isUserInteractionEnabled = false
        scrollView.addSubview(dividerView)

        emptyLabel.font = KeyboardTypography.font(ClipRowLook.textSize, variant: .light)
        emptyLabel.textColor = KeyboardStyle.secondaryLabelColor
        emptyLabel.textAlignment = .center
        // A long line wraps before it shrinks.
        emptyLabel.numberOfLines = 0
        emptyLabel.adjustsFontSizeToFitWidth = true
        emptyLabel.minimumScaleFactor = 0.7
        emptyLabel.isHidden = true
        scrollView.addSubview(emptyLabel)
    }

    private static let fadeAnimationKey = "KeyboardClipsDrawerFade"

    /// The part of the list that shows whole, from its top to its bottom, down the list: inside
    /// the drawer and clear of an edge the list fades out at.
    var wholeRange: ClosedRange<CGFloat> {
        let fadeLength = filterLayout.fadeLength
        let top = scrollView.contentOffset.y
            + (fadedEdges?.above == true ? fadeLength : KeyboardClipsDrawerLayout.edgeInset)
        let bottom = scrollView.contentOffset.y + scrollView.bounds.height
            - (fadedEdges?.below == true ? fadeLength : KeyboardClipsDrawerLayout.edgeInset)
        return top...max(top, bottom)
    }

    /// Fades the list out toward an edge that more of it continues past, and shows it whole at an
    /// edge it ends at. The fade at an edge eases in as the list scrolls away from that edge and
    /// out as it reaches it; a list that was just shown has its fades from the start.
    private func updateFade() {
        let height = scrollView.bounds.height
        let fade = height > 0 ? min(filterLayout.fadeLength / height, 0.5) : 0
        let edges = (
            above: scrollView.contentOffset.y > 0.5,
            below: scrollView.contentOffset.y < scrollView.contentSize.height - height - 0.5
        )
        let colors = [
            edges.above ? UIColor.clear : UIColor.black,
            UIColor.black,
            UIColor.black,
            edges.below ? UIColor.clear : UIColor.black,
        ].map(\.cgColor)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = fadeView.bounds.insetBy(dx: -max(layout.sideRoom - horizontalInset, 0), dy: 0)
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

    /// A mask that fades `view` out at the list's edges as the list fades now, then eases that
    /// fade away over `duration`.
    func edgeFadeMask(for view: UIView, easingAwayOver duration: TimeInterval) -> CALayer {
        let mask = CAGradientLayer()
        let solid = Array(repeating: UIColor.black.cgColor, count: 4)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask.frame = view.layer.convert(fadeMask.frame, from: fadeView.layer)
        mask.locations = fadeMask.locations
        mask.colors = solid
        CATransaction.commit()
        let ease = CABasicAnimation(keyPath: "colors")
        ease.fromValue = fadeMask.presentation()?.colors ?? fadeMask.colors
        ease.toValue = solid
        ease.duration = duration
        ease.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        mask.add(ease, forKey: "colors")
        return mask
    }
}

extension KeyboardClipsDrawerView: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        followFilterPull()
        updateFade()
    }
}
