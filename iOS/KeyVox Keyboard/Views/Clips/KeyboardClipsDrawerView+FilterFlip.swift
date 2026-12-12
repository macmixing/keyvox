import KeyVoxClips
import UIKit

extension KeyboardClipsDrawerView {
    /// The old tiles stay in their visible slots, independent of clip identity. Reuse
    /// offscreen tiles in the results and keep only visible departures until the turn ends.
    func flipResults(clearing: Bool) {
        let oldViewport = scrollView.bounds
        // When closing the bar the new viewport starts higher. Keep the old slots
        // at their screen positions and clip partially visible tiles to the old list.
        let departures = UIView(frame: scrollView.convert(oldViewport, to: self))
        departures.bounds = oldViewport
        departures.clipsToBounds = true
        departures.isUserInteractionEnabled = false
        departures.accessibilityElementsHidden = true
        addSubview(departures)
        var outgoing: [KeyboardClipsDrawerTileView] = []
        var reusable: [TileKey: KeyboardClipsDrawerTileView] = [:]
        for (section, run) in tiles.enumerated() {
            for tile in run {
                if oldViewport.intersects(tile.frame) {
                    departures.addSubview(tile)
                    outgoing.append(tile)
                } else {
                    reusable[TileKey(section: section, clipID: tile.model.clipID)] = tile
                }
            }
        }

        scrollView.isUserInteractionEnabled = false
        scrollView.setContentOffset(.zero, animated: false)
        content = source.filtered(by: filters.picks)
        tiles = content.sections.enumerated().map { section, run in
            run.tiles.map { model in
                let key = TileKey(section: section, clipID: model.clipID)
                return reusable.removeValue(forKey: key) ?? makeTile(model)
            }
        }
        reusable.values.forEach { $0.removeFromSuperview() }
        updateEmptyLabel()
        setNeedsLayout()
        layoutIfNeeded()
        let viewport = scrollView.bounds
        let incoming = allTiles.filter { viewport.intersects($0.frame) }
        let rightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let direction: KeyboardKeyFlipWave.Direction = rightToLeft == clearing ? .leftToRight : .rightToLeft
        filterFlip.run(
            outgoing: outgoing,
            incoming: incoming,
            in: scrollView,
            duration: KeyboardKeyFlipWave.duration,
            reduceMotion: UIAccessibility.isReduceMotionEnabled,
            turn: { _, frame in
                KeyboardKeyFlipWave.KeyTurn(
                    timing: KeyboardKeyFlipWave.timing(
                        forKeyAt: CGPoint(x: frame.midX, y: frame.midY),
                        in: viewport.size,
                        direction: direction
                    ),
                    axis: KeyboardKeyFlipWave.drawerAxis
                )
            },
            onEnd: { [weak self] in
                departures.removeFromSuperview()
                self?.scrollView.isUserInteractionEnabled = true
                self?.applyPendingFilters()
            }
        )
    }
}
