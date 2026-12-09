import KeyVoxClips
import UIKit

/// Moving a starred clip in the keyboard's Clips drawer, as the app's Clips drawer does: a long
/// press lifts a clip over the list, the other tiles standing back, a drag moves it among the
/// starred clips while they make room where it would land (`ClipReorderLanding`), and letting go
/// puts it there. Dragged past the top or bottom of the drawer, the clip scrolls the list
/// (`KeyboardClipsDrawerAutoscroll`). Scratch never moves, and nothing reorders by itself. The
/// same long press grows a tile whose text is cut off (`KeyboardClipsDrawerView+Grow`): a clip
/// until it starts to be dragged, and Scratch for as long as it is held.
extension KeyboardClipsDrawerView {
    private static let settleDuration: TimeInterval = 0.3

    func configureReorder() {
        let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(handleReorderPress(_:)))
        recognizer.minimumPressDuration = ClipRowLook.liftDelay
        scrollView.addGestureRecognizer(recognizer)
    }

    /// Puts a lifted clip back where it was, when the drawer goes away under it.
    func endReorder() {
        guard lift != nil else { return }
        liftAutoscroll.stop()
        lift = nil
        scrollView.isScrollEnabled = true
        (clipTiles + [scratchTile].compactMap { $0 }).forEach {
            $0.isLifted = false
            $0.isResting = false
        }
        layoutTiles()
    }

    @objc
    private func handleReorderPress(_ recognizer: UILongPressGestureRecognizer) {
        let y = recognizer.location(in: scrollView).y
        let fingerY = recognizer.location(in: self).y
        switch recognizer.state {
        case .began:
            let location = recognizer.location(in: scrollView)
            if let index = clipTiles.firstIndex(where: { $0.frame.contains(location) }) {
                beginLift(at: index, y: y, fingerY: fingerY)
                if clipTiles[index].isTextCutOff {
                    grow(clipTiles[index], at: index)
                }
            } else if let scratchTile, scratchTile.frame.contains(location), scratchTile.isTextCutOff {
                // Scratch does not lift; it keeps its held-down look until it has grown.
                scratchTile.showsPress = true
                scratchTile.isHighlighted = false
                grow(scratchTile, at: clipTiles.count)
            } else {
                // A press that lifts and grows nothing is no long press.
                recognizer.isEnabled = false
                recognizer.isEnabled = true
            }
        case .changed:
            lift?.fingerY = fingerY
            moveLift(to: y)
        case .ended:
            guard lift != nil else {
                shrinkGrownTile(to: layout.frame(at: clipTiles.count))
                return
            }
            dropLift(at: y)
        case .cancelled, .failed:
            guard let lift else {
                shrinkGrownTile(to: layout.frame(at: clipTiles.count))
                return
            }
            liftAutoscroll.stop()
            shrinkGrownTile(to: layout.frame(at: lift.index))
            settle { self.endReorder() }
        default:
            break
        }
    }

    private func beginLift(at index: Int, y: CGFloat, fingerY: CGFloat) {
        lift = Lift(index: index, startY: y, destination: index, startFingerY: fingerY, fingerY: fingerY)
        scrollView.isScrollEnabled = false
        liftAutoscroll.start()
        let tile = clipTiles[index]
        // The long press takes the tile's touch away, and its held-down look with it; the tile
        // keeps that look until the lifted look takes its place.
        tile.showsPress = true
        tile.isHighlighted = false
        tile.liftScale = layout.liftScale
        scrollView.bringSubviewToFront(tile)
        settle {
            for other in self.clipTiles + [self.scratchTile].compactMap({ $0 }) where other !== tile {
                other.isResting = true
            }
            tile.showsPress = false
            tile.isLifted = true
        }
    }

    /// Where the clip lifted at `lift.index` would land with the finger at `y`, and how the
    /// starred clips make room; the clip stays among the starred clips however far it is dragged.
    private func landing(for lift: Lift, y: CGFloat) -> ClipReorderLanding {
        let step = layout.step
        let offset = min(
            max(y - lift.startY, -CGFloat(lift.index) * step),
            CGFloat(clipTiles.count - 1 - lift.index) * step
        )
        return ClipReorderLanding(count: clipTiles.count, liftedIndex: lift.index, step: step, offset: offset)
    }

    private func moveLift(to y: CGFloat) {
        guard var lift else { return }
        let landing = landing(for: lift, y: y)
        let layout = layout
        let frame = layout.frame(at: lift.index).offsetBy(dx: 0, dy: landing.offset(at: lift.index))
        if grownTile != nil {
            // A grown clip stays put under a finger that only rests on it, and shrinks back to
            // one row as the drag starts, so where it is going shows.
            guard abs(y - lift.startY) > Self.growDragDistance else { return }
            shrinkGrownTile(to: frame)
        }
        place(clipTiles[lift.index], in: frame)
        guard landing.destination != lift.destination else { return }
        lift.destination = landing.destination
        self.lift = lift
        onReorderStep?()
        settle {
            for index in self.clipTiles.indices where index != lift.index {
                self.place(self.clipTiles[index], in: layout.frame(at: index).offsetBy(dx: 0, dy: landing.offset(at: index)))
            }
        }
    }

    /// Scrolls the list for a frame `duration` long while the lifted clip is held past what shows
    /// whole at the top with the finger above where it touched down, or at the bottom with the
    /// finger below it, and keeps the clip under the finger.
    func scrollLift(by duration: TimeInterval) {
        guard let lift, grownTile == nil else { return }
        let tile = clipTiles[lift.index]
        // Which way the finger has gone from where it touched down in the drawer, however far the
        // list has scrolled since: a clip taken up and brought back down scrolls the list down.
        let drag = lift.fingerY - lift.startFingerY
        let whole = wholeRange
        let top = tile.center.y - tile.bounds.height / 2
        let bottom = tile.center.y + tile.bounds.height / 2
        let overshoot: CGFloat
        if drag < 0, top < whole.lowerBound {
            overshoot = top - whole.lowerBound
        } else if drag > 0, bottom > whole.upperBound {
            overshoot = bottom - whole.upperBound
        } else {
            return
        }
        let distance = KeyboardClipsDrawerAutoscroll.distance(
            overshoot: overshoot,
            tileHeight: layout.tileHeight,
            duration: duration
        )
        let maximumOffset = max(scrollView.contentSize.height - bounds.height, 0)
        let offset = min(max(scrollView.contentOffset.y + distance, 0), maximumOffset)
        guard offset != scrollView.contentOffset.y else { return }
        scrollView.contentOffset.y = offset
        moveLift(to: lift.fingerY + offset)
    }

    private func dropLift(at y: CGFloat) {
        liftAutoscroll.stop()
        guard let lift else { return }
        // A clip let go where it grew shrinks back into its place.
        shrinkGrownTile(to: layout.frame(at: lift.index))
        let destination = landing(for: lift, y: y).destination
        if destination != lift.index {
            clipTiles.insert(clipTiles.remove(at: lift.index), at: destination)
            onReorder?(clipTiles.compactMap(\.model.clipID))
        }
        settle { self.endReorder() }
    }

    private func settle(_ changes: @escaping () -> Void) {
        UIView.animate(
            withDuration: Self.settleDuration,
            delay: 0,
            usingSpringWithDamping: 1,
            initialSpringVelocity: 0,
            options: [.beginFromCurrentState, .allowUserInteraction],
            animations: changes
        )
    }
}
