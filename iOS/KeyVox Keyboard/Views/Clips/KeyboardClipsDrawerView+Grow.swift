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
        guard let tile = grownTile else { return }
        grownTile = nil
        scrollView.isScrollEnabled = lift == nil
        tile.isGrown = false
    }

    /// Eases `tile` into `frame`, one row or grown; its border, its shadow, and its text follow.
    private func resize(_ tile: KeyboardClipsDrawerTileView, to frame: CGRect, isGrown: Bool) {
        // A shrinking tile keeps its backing until it is back in its place.
        tile.isShrinking = isGrown == false
        UIView.animate(
            withDuration: Self.growDuration,
            delay: 0,
            options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
            animations: {
                tile.showsPress = false
                tile.isGrown = isGrown
                self.place(tile, in: frame)
                tile.layoutIfNeeded()
            },
            completion: { _ in
                guard isGrown == false, tile.isGrown == false else { return }
                tile.isShrinking = false
            }
        )
    }
}
