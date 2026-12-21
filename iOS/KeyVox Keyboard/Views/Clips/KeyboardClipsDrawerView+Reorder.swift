import KeyVoxClips
import UIKit

/// Moving a clip in a Clips drawer: a long press lifts a clip of the run that reorders over the
/// list, the other tiles standing back; a drag moves it among that run's clips in any direction,
/// the lifted clip taking the width of the place it would land in and the others moving to make
/// room there (`ClipReorderArrangement`); and letting go puts it there. Dragged past the top or
/// bottom of the drawer, the clip scrolls the list (`KeyboardClipsDrawerAutoscroll`). The other
/// runs never move, and nothing reorders by itself. The same long press grows a tile whose text
/// is cut off (`KeyboardClipsDrawerView+Grow`): a clip that lifts until it starts to be dragged,
/// and any other tile for as long as it is held.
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
        allTiles.forEach {
            $0.isLifted = false
            $0.isResting = false
        }
        dividerView.alpha = 1
        layoutTiles()
        onReorderingChange?(false)
        showPendingContent()
    }

    @objc
    private func handleReorderPress(_ recognizer: UILongPressGestureRecognizer) {
        let point = recognizer.location(in: scrollView)
        let finger = recognizer.location(in: self)
        switch recognizer.state {
        case .began:
            closeSwipe(animated: true)
            guard let place = tilePlace(at: point) else {
                // A press that lifts and grows nothing is no long press.
                recognizer.isEnabled = false
                recognizer.isEnabled = true
                return
            }
            let tile = tiles[place.section][place.index]
            if !filters.isActive, content.sections[place.section].isReorderable {
                beginLift(at: place.index, in: place.section, point: point, finger: finger)
                if tile.isTextCutOff {
                    grow(tile)
                }
            } else if tile.isTextCutOff {
                // A tile that does not lift keeps its held-down look until it has grown.
                tile.showsPress = true
                tile.isHighlighted = false
                grow(tile)
            } else {
                recognizer.isEnabled = false
                recognizer.isEnabled = true
            }
        case .changed:
            lift?.finger = finger
            moveLift(to: point)
        case .ended:
            guard lift != nil else {
                shrinkGrownTile()
                return
            }
            dropLift(at: point)
        case .cancelled, .failed:
            guard let lift, let section = reorderableSection else {
                shrinkGrownTile()
                return
            }
            liftAutoscroll.stop()
            shrinkGrownTile(to: layout.frame(section: section, index: lift.index))
            settle { self.endReorder() }
        default:
            break
        }
    }

    private func beginLift(at index: Int, in section: Int, point: CGPoint, finger: CGPoint) {
        let tile = tiles[section][index]
        lift = Lift(
            index: index,
            startPoint: point,
            startCenter: tile.center,
            destination: index,
            startFinger: finger,
            finger: finger
        )
        scrollView.isScrollEnabled = false
        liftAutoscroll.start()
        // The long press takes the tile's touch away, and its held-down look with it; the tile
        // keeps that look until the lifted look takes its place.
        tile.showsPress = true
        tile.isHighlighted = false
        tile.liftScale = layout.liftScale
        scrollView.bringSubviewToFront(tile)
        onReorderingChange?(true)
        settle {
            for other in self.allTiles where other !== tile {
                other.isResting = true
            }
            self.dividerView.alpha = KeyboardClipsDrawerTileView.restingOpacity
            tile.showsPress = false
            tile.isLifted = true
        }
    }

    /// Where the lifted clip's middle is with the finger at `point`: where it was moved as far as
    /// the finger has moved since it lifted.
    private func probe(for lift: Lift, at point: CGPoint) -> CGPoint {
        CGPoint(
            x: lift.startCenter.x + point.x - lift.startPoint.x,
            y: lift.startCenter.y + point.y - lift.startPoint.y
        )
    }

    /// Where the lifted clip shows with its middle at `probe`: as wide as the place it would land
    /// in (`destination`), kept inside the drawer's sides and between its run's first and last
    /// rows.
    private func liftedFrame(at probe: CGPoint, destination: Int, in section: Int, layout: KeyboardClipsDrawerLayout) -> CGRect {
        let size = layout.frame(section: section, index: destination).size
        let first = layout.frame(section: section, index: 0)
        let last = layout.frame(section: section, index: max(tiles[section].count - 1, 0))
        let x = min(max(probe.x - size.width / 2, 0), max(layout.width - size.width, 0))
        let y = min(max(probe.y, first.midY), last.midY) - size.height / 2
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// The layout with the tiles of `section` as they would stand with the tile at `liftedIndex`
    /// let go at `destination` (`ClipReorderArrangement`): Scratch on a row of its own after the
    /// clips when it would land last, and in a slot like any clip otherwise.
    private func landingLayout(section: Int, liftedIndex: Int, destination: Int) -> KeyboardClipsDrawerLayout {
        var layout = self.layout
        let arrangement = ClipReorderArrangement(count: tiles[section].count, liftedIndex: liftedIndex, destination: destination)
        let last = tiles[section].indices.first { arrangement.place(of: $0) == tiles[section].count - 1 }
        layout.sections[section].trailsFullWidth = last.map { tiles[section][$0].model.clipID == nil } ?? false
        return layout
    }

    private func moveLift(to point: CGPoint) {
        guard var lift, let section = reorderableSection else { return }
        let probe = probe(for: lift, at: point)
        let destination = self.layout.landingIndex(section: section, at: probe)
        let layout = landingLayout(section: section, liftedIndex: lift.index, destination: destination)
        let frame = liftedFrame(at: probe, destination: destination, in: section, layout: layout)
        let tile = tiles[section][lift.index]
        if grownTile != nil {
            // A grown clip stays put under a finger that only rests on it, and shrinks back as the
            // drag starts, so where it is going shows.
            let distance = hypot(point.x - lift.startPoint.x, point.y - lift.startPoint.y)
            guard distance > Self.growDragDistance else { return }
            shrinkGrownTile(to: frame)
        }
        if tile.bounds.size != frame.size {
            settle {
                tile.bounds = CGRect(origin: .zero, size: frame.size)
                tile.layoutIfNeeded()
            }
        }
        tile.center = CGPoint(x: frame.midX, y: frame.midY)
        guard destination != lift.destination else { return }
        lift.destination = destination
        self.lift = lift
        onReorderStep?()
        // Room for Scratch's own row at the bottom, where it would land last, until it is let go.
        scrollView.contentSize.height = max(self.layout.contentHeight, layout.contentHeight)
        let arrangement = ClipReorderArrangement(
            count: tiles[section].count,
            liftedIndex: lift.index,
            destination: destination
        )
        settle {
            for index in self.tiles[section].indices where index != lift.index {
                self.place(
                    self.tiles[section][index],
                    in: layout.frame(section: section, index: arrangement.place(of: index))
                )
                self.tiles[section][index].layoutIfNeeded()
            }
            // The runs after it, and the line before them, follow its rows as they would land.
            for later in self.tiles.indices where later > section {
                for (index, tile) in self.tiles[later].enumerated() {
                    self.place(tile, in: layout.frame(section: later, index: index))
                    tile.layoutIfNeeded()
                }
            }
            self.dividerFrame(in: layout).map { self.dividerView.frame = $0 }
        }
    }

    /// Scrolls the list for a frame `duration` long while the lifted clip is held past what shows
    /// whole at the top with the finger above where it touched down, or at the bottom with the
    /// finger below it, and keeps the clip under the finger.
    func scrollLift(by duration: TimeInterval) {
        guard let lift, let section = reorderableSection, grownTile == nil else { return }
        let tile = tiles[section][lift.index]
        // Which way the finger has gone from where it touched down in the drawer, however far the
        // list has scrolled since: a clip taken up and brought back down scrolls the list down.
        let drag = lift.finger.y - lift.startFinger.y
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
        let maximumOffset = max(scrollView.contentSize.height - scrollView.bounds.height, 0)
        let offset = min(max(scrollView.contentOffset.y + distance, 0), maximumOffset)
        guard offset != scrollView.contentOffset.y else { return }
        scrollView.contentOffset.y = offset
        moveLift(to: convert(lift.finger, to: scrollView))
    }

    private func dropLift(at point: CGPoint) {
        liftAutoscroll.stop()
        guard let lift, let section = reorderableSection else { return }
        let destination = self.layout.landingIndex(section: section, at: probe(for: lift, at: point))
        let layout = landingLayout(section: section, liftedIndex: lift.index, destination: destination)
        // A clip let go where it grew shrinks back into its new place.
        shrinkGrownTile(to: layout.frame(section: section, index: destination))
        if destination != lift.index {
            let orderID = tiles[section][lift.index].model.orderID
            moveTile(in: section, from: lift.index, to: destination)
            onMove?(orderID, destination)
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
