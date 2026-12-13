import UIKit

/// A held tile growing to show more of its text: a tile whose text is cut off on its one line
/// grows as wide as the drawer, and to two rows tall only when one full-width line does not hold
/// the text, over its neighbors, which stay where they are: a tile in the leading column grows
/// toward the trailing side and one in the trailing column toward the leading side; down, up, or
/// about its middle as the drawer has room
/// (`KeyboardClipsDrawerLayout.grownFrame`). It shrinks back to its place when it is let go or,
/// for a clip that lifted, as it starts to be dragged.
extension KeyboardClipsDrawerView {
    private static let growDuration: TimeInterval = 0.25
    /// How far a finger moves on a grown clip before that is a drag, which shrinks the clip.
    static let growDragDistance: CGFloat = 10

    /// Grows `tile` over its neighbors.
    func grow(_ tile: KeyboardClipsDrawerTileView) {
        guard grownTile == nil, let resting = frame(of: tile) else { return }
        grownTile = tile
        scrollView.isScrollEnabled = false
        scrollView.bringSubviewToFront(tile)
        // One row as wide as the drawer when that holds the text, two when it does not.
        let rows = tile.textNeedsMoreThanOneLine(widerBy: layout.width - resting.width) ? 2 : 1
        resize(tile, to: layout.grownFrame(from: resting, within: wholeRange, rows: rows), isGrown: true)
    }

    /// Shrinks the grown tile back to one row, in `frame`, or in its own place.
    func shrinkGrownTile(to frame: CGRect? = nil) {
        guard let tile = grownTile else { return }
        let resting = frame ?? self.frame(of: tile)
        grownTile = nil
        scrollView.isScrollEnabled = lift == nil
        resting.map { resize(tile, to: $0, isGrown: false) }
        showPendingContent()
    }

    /// Lets go of a grown tile at once, when the drawer goes away under it.
    func endGrow() {
        guard let tile = grownTile ?? coveringTile else { return }
        grownTile = nil
        scrollView.isScrollEnabled = lift == nil
        tile.isGrown = false
        tile.isOverNeighbors = false
        uncoverTiles()
    }

    /// Eases `tile` into `frame`, one row or grown; its border, its shadow, its text, and its look
    /// follow. The tiles under it are cut away where it is until it is back in its place, so none
    /// of them shows through it as its backing fades.
    private func resize(_ tile: KeyboardClipsDrawerTileView, to frame: CGRect, isGrown: Bool) {
        if isGrown {
            cover(with: tile)
        } else {
            coverLink?.isPaused = false
        }
        UIView.animate(
            withDuration: Self.growDuration,
            delay: 0,
            options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
            animations: {
                tile.showsPress = false
                tile.isGrown = isGrown
                tile.isOverNeighbors = isGrown
                self.place(tile, in: frame)
                tile.layoutIfNeeded()
            },
            completion: { _ in
                guard isGrown == false, tile.isGrown == false, self.coveringTile === tile else { return }
                self.uncoverTiles()
                self.applyPendingFilters()
            }
        )
    }

    private func cover(with tile: KeyboardClipsDrawerTileView) {
        coverLink?.invalidate()
        coveringTile = tile
        let link = CADisplayLink(target: self, selector: #selector(cutAwayCoveredTiles))
        link.add(to: .main, forMode: .common)
        coverLink = link
        cutAwayCoveredTiles()
    }

    private func uncoverTiles() {
        coverLink?.invalidate()
        coverLink = nil
        coveringTile = nil
        allTiles.forEach { $0.layer.mask = nil }
    }

    /// Cuts each tile under the covering tile away where the covering tile is now, as drawn, and
    /// stops cutting while the tile is grown and no tile moves, until it shrinks back.
    @objc
    private func cutAwayCoveredTiles() {
        guard let tile = coveringTile else { return }
        let cover = (tile.layer.presentation() ?? tile.layer).frame
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for other in allTiles where other !== tile {
            let shown = other.layer.presentation() ?? other.layer
            guard shown.frame.intersects(cover) else {
                other.layer.mask = nil
                continue
            }
            let path = UIBezierPath(rect: shown.bounds)
            path.append(UIBezierPath(
                roundedRect: cover.offsetBy(dx: -shown.frame.minX, dy: -shown.frame.minY),
                cornerRadius: KeyboardStyle.keyCornerRadius
            ))
            let mask = other.layer.mask as? CAShapeLayer ?? CAShapeLayer()
            mask.fillRule = .evenOdd
            mask.frame = shown.bounds
            mask.path = path.cgPath
            other.layer.mask = mask
        }
        CATransaction.commit()
        if tile.isGrown, allTiles.allSatisfy({ $0.layer.animationKeys() == nil }) {
            coverLink?.isPaused = true
        }
    }
}
