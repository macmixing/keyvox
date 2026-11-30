import UIKit

/// Plays the key flip between two sets of keys (`KeyboardKeyFlipWave`): the leaving keys turn over
/// edge-on as the wave reaches them, and the arriving keys turn in from edge-on where it has
/// passed, or, with Reduce Motion, the two sets crossfade. A key in both sets turns over in place.
///
/// A key that is laid out somewhere else, or at another size, than it was before the flip
/// (`appearances(of:)`) travels there as it turns: it turns away as it was, changes to its new
/// size while it is edge-on, where the change cannot be seen, and turns in as it is now, so it is
/// never drawn stretched. That is how the keyboard splits and joins; with Reduce Motion such keys
/// fade out where they were and in where they are, with the keyboard empty between
/// (`KeyboardKeyFlipWave.FadeThrough`). A flip that starts while one still plays carries on from
/// how the keys look at that moment.
///
/// Only the keys' layers are animated, on top of where the keys already are, so the arriving keys
/// take touches from the start, nothing is drawn off screen or kept, and every theme's keys turn
/// as they are drawn.
final class KeyboardKeyFlipTransition {
    private static let animationKey = "KeyboardKeyFlip"
    /// How far away a turning key is seen from, in points, which sets how much it narrows toward
    /// its far edge.
    private static let viewingDistance: CGFloat = 400
    /// The least a key is seen from, in times its length across the axis it turns about: a key
    /// much longer that way, as the space bar turning sideways is, is seen from further away, or
    /// its near end would swing out over the keys around it.
    private static let viewingDistanceInKeyLengths: CGFloat = 5
    /// How many steps a quarter turn is drawn in.
    private static let stepsPerTurn = 6

    /// How a view looked before the flip: where it lay, how large, and the same of every layer
    /// drawn inside it.
    struct Appearance {
        fileprivate let shape: LayerShape
        fileprivate let transform: CATransform3D
        /// How strongly the view showed while a flip was turning it; nil for a view at rest.
        fileprivate let opacity: Float?
        /// Whether the view was caught partway through a flip.
        fileprivate let isTurning: Bool
        fileprivate let sublayers: [LayerShape]
    }

    /// Where a layer lies in the layer it is in, how large it is, and the outlines it draws.
    fileprivate struct LayerShape {
        let layer: CALayer
        let position: CGPoint
        let bounds: CGRect
        let shadowPath: CGPath?
        let path: CGPath?

        /// The shape `layer` has on `shown`, the layer itself or how it shows now.
        init(of layer: CALayer, on shown: CALayer) {
            self.layer = layer
            position = shown.position
            bounds = shown.bounds
            shadowPath = shown.shadowPath
            path = (shown as? CAShapeLayer)?.path
        }
    }

    private var animatedLayers: [CALayer] = []
    private var onEnd: (() -> Void)?
    /// Counts the flips started, so a flip that was cut short does not end the one after it.
    private var generation = 0

    /// Whether a flip is playing.
    var isRunning: Bool { onEnd != nil }

    /// How `views` look now, to flip them from once they are laid out anew; while a flip plays,
    /// how it shows them at this moment.
    func appearances(of views: [UIView]) -> [ObjectIdentifier: Appearance] {
        let isRunning = isRunning
        func shape(of layer: CALayer) -> LayerShape {
            LayerShape(of: layer, on: isRunning ? layer.presentation() ?? layer : layer)
        }
        func descendants(of layer: CALayer) -> [CALayer] {
            (layer.sublayers ?? []).flatMap { [$0] + descendants(of: $0) }
        }
        var appearances: [ObjectIdentifier: Appearance] = [:]
        for view in views {
            let shown = isRunning ? view.layer.presentation() ?? view.layer : view.layer
            appearances[ObjectIdentifier(view)] = Appearance(
                shape: shape(of: view.layer),
                transform: shown.transform,
                opacity: isRunning ? shown.opacity : nil,
                isTurning: isRunning && CATransform3DIsIdentity(shown.transform) == false,
                sublayers: descendants(of: view.layer).map(shape(of:))
            )
        }
        return appearances
    }

    /// Turns `outgoing` over into `incoming`, both laid out in `container`, and calls `onEnd` once
    /// the keys have settled or the flip was cut short by `finish()`.
    /// - Parameters:
    ///   - duration: How long the whole wave takes.
    ///   - before: How the views that moved or changed size looked before they were laid out as
    ///     they are now; each travels from there as it turns.
    ///   - fadeThrough: With Reduce Motion, how keys that changed places fade out and in again;
    ///     without it the two sets crossfade.
    ///   - turn: How the view with this frame in `container` turns.
    func run(
        outgoing: [UIView],
        incoming: [UIView],
        in container: UIView,
        duration: TimeInterval,
        reduceMotion: Bool,
        from before: [ObjectIdentifier: Appearance] = [:],
        fadeThrough: KeyboardKeyFlipWave.FadeThrough? = nil,
        turn: (UIView, CGRect) -> KeyboardKeyFlipWave.KeyTurn,
        onEnd: @escaping () -> Void
    ) {
        finish()
        generation += 1
        let generation = generation
        self.onEnd = onEnd

        let arriving = Set(incoming.map(ObjectIdentifier.init))
        let leaving = Set(outgoing.map(ObjectIdentifier.init))

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.generation == generation else { return }
            self.end()
        }
        for key in outgoing + incoming.filter({ leaving.contains(ObjectIdentifier($0)) == false }) {
            let leaves = leaving.contains(ObjectIdentifier(key))
            let arrives = arriving.contains(ObjectIdentifier(key))
            let animation: CAAnimation?
            if reduceMotion, let fadeThrough {
                let appearance = before[ObjectIdentifier(key)]
                animation = Self.fade(leaves: leaves, arrives: arrives, through: fadeThrough, from: appearance)
                for shape in appearance?.sublayers ?? [] {
                    guard let change = Self.change(of: shape, at: fadeThrough.changeover, duration: duration) else { continue }
                    add(change, to: shape.layer, staysAfterEnd: false)
                }
            } else if reduceMotion {
                animation = Self.crossfade(leaves: leaves, arrives: arrives)
            } else {
                let keyTurn = turn(key, key.convert(key.bounds, to: container))
                let appearance = before[ObjectIdentifier(key)]
                // A key caught partway through a flip carries on at once, wherever the wave is.
                let timing = appearance?.isTurning == true
                    ? KeyboardKeyFlipWave.KeyTiming(
                        start: 0,
                        turnover: keyTurn.timing.turnover - keyTurn.timing.start,
                        end: keyTurn.timing.end - keyTurn.timing.start
                    )
                    : keyTurn.timing
                animation = Self.flip(
                    key.layer,
                    timing: timing,
                    axis: keyTurn.axis,
                    duration: duration,
                    leaves: leaves,
                    arrives: arrives,
                    from: appearance
                )
                for shape in appearance?.sublayers ?? [] {
                    guard let change = Self.change(of: shape, at: timing.turnover, duration: duration) else { continue }
                    add(change, to: shape.layer, staysAfterEnd: false)
                }
            }
            guard let animation else { continue }
            // A leaving key stays gone until its page is hidden in `onEnd`.
            add(animation, to: key.layer, staysAfterEnd: arrives == false)
        }
        CATransaction.commit()
    }

    /// Ends a flip under way at once, leaving the arriving keys as they lie.
    func finish() {
        guard onEnd != nil else { return }
        generation += 1
        end()
    }

    private func add(_ animation: CAAnimation, to layer: CALayer, staysAfterEnd: Bool) {
        if staysAfterEnd {
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
        }
        layer.add(animation, forKey: Self.animationKey)
        animatedLayers.append(layer)
    }

    private func end() {
        animatedLayers.forEach { $0.removeAnimation(forKey: Self.animationKey) }
        animatedLayers.removeAll()
        let onEnd = onEnd
        self.onEnd = nil
        onEnd?()
    }

    /// A key fading out, in, or, when it stays, not at all.
    private static func crossfade(leaves: Bool, arrives: Bool) -> CAAnimation? {
        guard leaves != arrives else { return nil }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = leaves ? 1 : 0
        fade.toValue = leaves ? 0 : 1
        fade.duration = KeyboardKeyFlipWave.crossfadeDuration
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return fade
    }

    /// A key fading out as it was and, once the keyboard has shown empty, in as it is now, or only
    /// out or only in when it shows on one side of the change alone.
    private static func fade(
        leaves: Bool,
        arrives: Bool,
        through pace: KeyboardKeyFlipWave.FadeThrough,
        from appearance: Appearance?
    ) -> CAAnimation {
        let shown = CAKeyframeAnimation(keyPath: "opacity")
        shown.values = [appearance?.opacity ?? (leaves ? 1 : 0), 0, 0, arrives ? 1 : 0]
        shown.keyTimes = [0, pace.fadeOutDuration, pace.fadeOutDuration + pace.emptyDuration, pace.duration]
            .map { NSNumber(value: $0 / pace.duration) }
        shown.timingFunctions = [
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .linear),
            CAMediaTimingFunction(name: .easeInEaseOut),
        ]
        let group = CAAnimationGroup()
        group.duration = pace.duration
        group.animations = [shown]
            + (appearance.flatMap { change(of: $0.shape, at: pace.changeover, duration: pace.duration) }.map { [$0] } ?? [])
        group.animations?.forEach { $0.duration = pace.duration }
        return group
    }

    /// A key turning away edge-on from `timing.start`, turning in from edge-on at
    /// `timing.turnover`, or both in turn, shown only while it is the key in its place. A key that
    /// looked otherwise before (`appearance`) glides from where it lay as it turns, and takes its
    /// new size at `timing.turnover`.
    private static func flip(
        _ layer: CALayer,
        timing: KeyboardKeyFlipWave.KeyTiming,
        axis: CGVector,
        duration: TimeInterval,
        leaves: Bool,
        arrives: Bool,
        from appearance: Appearance?
    ) -> CAAnimation {
        let quarterTurn = CGFloat.pi / 2
        let size = CGSize(
            width: max(layer.bounds.width, appearance?.shape.bounds.width ?? 0),
            height: max(layer.bounds.height, appearance?.shape.bounds.height ?? 0)
        )
        let lengthAcrossAxis = (abs(axis.dy) * size.width) + (abs(axis.dx) * size.height)
        let perspective = -1 / max(viewingDistance, lengthAcrossAxis * viewingDistanceInKeyLengths)
        func turned(_ angle: CGFloat) -> CATransform3D {
            var transform = CATransform3DIdentity
            transform.m34 = perspective
            return CATransform3DRotate(transform, angle, axis.dx, axis.dy, 0)
        }
        // A key caught partway through a flip starts from how it shows, and only goes edge-on
        // again when it has to change there: to another size, or between showing and not.
        let turningFrom = appearance.flatMap { $0.isTurning ? $0.transform : nil }
        let changesAtTurnover = leaves != arrives
            || appearance.map { $0.shape.bounds.size != layer.bounds.size } ?? true
        let turnsAway = turningFrom == nil ? leaves : changesAtTurnover

        var times: [TimeInterval] = [0]
        var turns: [CATransform3D] = [turningFrom ?? turned(leaves ? 0 : -quarterTurn)]
        if turnsAway {
            // A key already turning swings on to edge-on from where it is.
            for step in (turningFrom == nil ? 0 : stepsPerTurn)...stepsPerTurn {
                let progress = Double(step) / Double(stepsPerTurn)
                times.append(timing.start + (timing.turnover - timing.start) * progress)
                // Picks up speed as it turns away.
                turns.append(turned(quarterTurn * CGFloat(progress * progress)))
            }
        }
        if arrives {
            // A key that stays as it is turns straight back to lie flat.
            for step in (turnsAway || turningFrom == nil ? 0 : stepsPerTurn)...stepsPerTurn {
                let progress = Double(step) / Double(stepsPerTurn)
                times.append(timing.turnover + (timing.end - timing.turnover) * progress)
                // Slows as it comes to lie flat.
                turns.append(turned(-quarterTurn * CGFloat((1 - progress) * (1 - progress))))
            }
        }
        times.append(duration)
        turns.append(turned(arrives ? 0 : quarterTurn))

        let turn = CAKeyframeAnimation(keyPath: "transform")
        turn.values = turns.map { NSValue(caTransform3D: $0) }
        turn.keyTimes = times.map { NSNumber(value: min($0 / duration, 1)) }

        let group = CAAnimationGroup()
        group.duration = duration
        group.animations = [turn]
        if leaves != arrives {
            let shown = CAKeyframeAnimation(keyPath: "opacity")
            shown.calculationMode = .discrete
            shown.values = [appearance?.opacity ?? (leaves ? 1 : 0), leaves ? 0 : 1]
            shown.keyTimes = [0, NSNumber(value: timing.turnover / duration), 1]
            group.animations?.append(shown)
        }
        if let appearance {
            if appearance.shape.position != layer.position {
                let glide = CAKeyframeAnimation(keyPath: "position")
                glide.values = [appearance.shape.position, appearance.shape.position, layer.position, layer.position]
                    .map { NSValue(cgPoint: $0) }
                glide.keyTimes = [0, timing.start, timing.end, duration].map { NSNumber(value: min($0 / duration, 1)) }
                glide.timingFunctions = [
                    CAMediaTimingFunction(name: .linear),
                    CAMediaTimingFunction(name: .easeInEaseOut),
                    CAMediaTimingFunction(name: .linear),
                ]
                group.animations?.append(glide)
            }
            group.animations? += changes(of: appearance.shape, at: timing.turnover, duration: duration)
        }
        group.animations?.forEach { $0.duration = duration }
        return group
    }

    /// A layer inside a key keeping the shape it had until the key is edge-on at `turnover`, then
    /// taking the shape it has now; nil for a layer whose shape is unchanged.
    private static func change(of shape: LayerShape, at turnover: TimeInterval, duration: TimeInterval) -> CAAnimation? {
        var animations = changes(of: shape, at: turnover, duration: duration)
        if shape.position != shape.layer.position {
            animations.append(change("position", from: NSValue(cgPoint: shape.position), to: NSValue(cgPoint: shape.layer.position), at: turnover, duration: duration))
        }
        guard animations.isEmpty == false else { return nil }
        let group = CAAnimationGroup()
        group.duration = duration
        group.animations = animations
        return group
    }

    /// The size and outlines of `shape`'s layer changing at `turnover` from what they were.
    private static func changes(of shape: LayerShape, at turnover: TimeInterval, duration: TimeInterval) -> [CAAnimation] {
        let layer = shape.layer
        var animations: [CAAnimation] = []
        if shape.bounds != layer.bounds {
            animations.append(change("bounds", from: NSValue(cgRect: shape.bounds), to: NSValue(cgRect: layer.bounds), at: turnover, duration: duration))
        }
        if let was = shape.shadowPath, let now = layer.shadowPath, was != now {
            animations.append(change("shadowPath", from: was, to: now, at: turnover, duration: duration))
        }
        if let was = shape.path, let now = (layer as? CAShapeLayer)?.path, was != now {
            animations.append(change("path", from: was, to: now, at: turnover, duration: duration))
        }
        return animations
    }

    /// The value at `keyPath` changing at `turnover`, all at once.
    private static func change(_ keyPath: String, from: Any, to: Any, at turnover: TimeInterval, duration: TimeInterval) -> CAAnimation {
        let change = CAKeyframeAnimation(keyPath: keyPath)
        change.calculationMode = .discrete
        change.values = [from, to]
        change.keyTimes = [0, NSNumber(value: min(turnover / duration, 1)), 1]
        change.duration = duration
        return change
    }
}
