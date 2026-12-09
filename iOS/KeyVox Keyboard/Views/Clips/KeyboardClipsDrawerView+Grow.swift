import UIKit

/// A held tile growing to show more of its text: a starred clip or Scratch whose text is cut off
/// on its one line grows to two rows tall, over its neighbors, which stay where they are, down,
/// up, or about its middle as the drawer has room (`KeyboardClipsDrawerLayout.grownFrame`), and
/// shrinks back to one row when it is let go or, for a clip, as it starts to be dragged.
extension KeyboardClipsDrawerView {
    private static let growDuration: TimeInterval = 0.25
    /// How far a finger moves on a grown clip before that is a drag, which shrinks the clip.
    static let growDragDistance: CGFloat = 10

    /// Grows `tile`, the tile at `index` down the list, over its neighbors.
    func grow(_ tile: KeyboardClipsDrawerTileView, at index: Int) {
        guard grownTile == nil else { return }
        grownTile = tile
        scrollView.isScrollEnabled = false
        scrollView.bringSubviewToFront(tile)
        resize(tile, to: layout.grownFrame(at: index, within: wholeRange), isGrown: true)
    }

    /// Shrinks the grown tile back to one row, in `frame`.
    func shrinkGrownTile(to frame: CGRect) {
        guard let tile = grownTile else { return }
        grownTile = nil
        scrollView.isScrollEnabled = lift == nil
        resize(tile, to: frame, isGrown: false)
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
        UIView.animate(
            withDuration: Self.growDuration,
            delay: 0,
            options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
            animations: {
                tile.showsPress = false
                tile.isGrown = isGrown
                self.place(tile, in: frame)
                tile.layoutIfNeeded()
            }
        )
    }
}
