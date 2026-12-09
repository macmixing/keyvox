import KeyVoxClips
import UIKit

/// Moving a starred clip in the keyboard's Clips drawer, as the app's Clips drawer does: a long
/// press lifts a clip over the list, the other tiles standing back, a drag moves it among the
/// starred clips while they make room where it would land (`ClipReorderLanding`), and letting go
/// puts it there. Scratch never moves, and nothing reorders by itself. The same long press grows
/// a tile whose text is cut off (`KeyboardClipsDrawerView+Grow`): a clip until it starts to be
/// dragged, and Scratch for as long as it is held.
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
        switch recognizer.state {
        case .began:
            let location = recognizer.location(in: scrollView)
            if let index = clipTiles.firstIndex(where: { $0.frame.contains(location) }) {
                beginLift(at: index, y: y)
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
            shrinkGrownTile(to: layout.frame(at: lift.index))
            settle { self.endReorder() }
        default:
            break
        }
    }

    private func beginLift(at index: Int, y: CGFloat) {
        lift = Lift(index: index, startY: y, destination: index)
        scrollView.isScrollEnabled = false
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

    private func dropLift(at y: CGFloat) {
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
