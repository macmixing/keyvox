import UIKit

/// The keyboard splitting or joining under two fingers, shown by the key flip
/// (`KeyboardKeyFlipTransition`): each half's keys turn over the way its finger was dragged, in a
/// wave that starts where the finger began and runs the way it moved, and every key travels to its
/// new place as it turns, taking its new width while it is edge-on. The second copy of a key the
/// split shows twice turns in from edge-on as the halves part, and turns away as they close. The
/// toolbar's buttons and the suggestion bar turn and travel with their half. With Reduce Motion
/// nothing moves: the keys fade out, the keyboard shows empty, and they fade in at their new
/// places, as the system's split keyboard does.
extension KeyboardKeyGridView {
    /// Changes the layout with `layout`, which splits or joins the keys to `state`, and flips the
    /// keys and `companions`, the views above the keys that move with them, all laid out in
    /// `container`, from how they look now to where it puts them, following `gesture`.
    func flip(
        toSplitState state: KeyboardSplitState,
        following gesture: KeyboardSplitGesture,
        alongside companions: [UIView],
        in container: UIView,
        layout: () -> Void
    ) {
        let views: [UIView] = keyViews + companions
        container.layoutIfNeeded()
        let reduceMotion = UIAccessibility.isReduceMotionEnabled

        func frames() -> [ObjectIdentifier: CGRect] {
            Dictionary(uniqueKeysWithValues: views.map { (ObjectIdentifier($0), $0.convert($0.bounds, to: container)) })
        }
        // A flip still playing is taken over from how it shows the keys at this moment.
        let before = keyFlipTransition.appearances(of: views)
        keyFlipTransition.finish()
        let shownBefore = views.filter { $0.isHidden == false }
        let framesBefore = frames()
        UIView.performWithoutAnimation {
            layout()
            container.layoutIfNeeded()
        }
        let shownAfter = views.filter { $0.isHidden == false }
        let framesAfter = frames()
        // Both copies of a key the split shows twice show while they turn.
        let page = currentPage
        page?.showDuplicateKeys(true)

        // Each view follows the finger of the half it lies in while the keyboard is split.
        let splitFrames = state.isSplit ? framesAfter : framesBefore
        let middle = convert(CGPoint(x: bounds.midX, y: 0), to: container).x
        let gesture = gesture.offset(by: convert(CGPoint.zero, to: container))
        let sweeps = [gesture.left, gesture.right].map {
            KeyboardKeyFlipWave.Sweep(from: $0.start, along: $0.movement)
        }
        func center(_ view: UIView) -> CGPoint {
            let frame = splitFrames[ObjectIdentifier(view)] ?? .zero
            return CGPoint(x: frame.midX, y: frame.midY)
        }
        /// Which half `view` lies in: 0 for the left, 1 for the right.
        func half(of view: UIView) -> Int {
            center(view).x < middle ? 0 : 1
        }
        let reaches = sweeps.indices.map { index in
            views.filter { half(of: $0) == index }.map { sweeps[index].distance(to: center($0)) }.max() ?? 0
        }
        keyFlipTransition.run(
            outgoing: shownBefore,
            incoming: shownAfter,
            in: container,
            duration: reduceMotion ? KeyboardKeyFlipWave.splitFadeThrough.duration : KeyboardKeyFlipWave.split.duration,
            reduceMotion: reduceMotion,
            from: before,
            fadeThrough: KeyboardKeyFlipWave.splitFadeThrough,
            turn: { view, _ in
                let half = half(of: view)
                return sweeps[half].turn(forKeyAt: center(view), reach: reaches[half], pace: KeyboardKeyFlipWave.split)
            }
        ) { [weak page] in
            guard let page else { return }
            page.showDuplicateKeys(page.isSplit)
        }
    }
}
