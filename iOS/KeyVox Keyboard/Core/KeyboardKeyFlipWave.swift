import CoreGraphics
import Foundation

/// The timing and direction of the key flip: a wave that crosses the keys, each key turning over
/// edge-on to leave and the key that takes its place turning in where the wave has passed. With
/// Reduce Motion the keys crossfade together instead, or, where they change places, fade out and
/// in again (`FadeThrough`).
///
/// A change of typing language sends the wave across the keyboard, left to right or right to
/// left, in about a third of a second, every key turning top over bottom. The keyboard splitting
/// or joining under two fingers sends a wave through each half the way that half's finger was
/// dragged (`Sweep`), and the keys turn over the same way. A drawer that opens beneath the keys
/// sends one wave that turns them away, side over side, and closing it sends another, going the
/// opposite way, that turns them back.
nonisolated enum KeyboardKeyFlipWave {
    /// Which way the wave crosses the keys.
    enum Direction {
        case leftToRight
        case rightToLeft
    }

    /// When one key leaves and the key in its place arrives, in seconds from the start of the wave.
    struct KeyTiming: Equatable {
        /// When the leaving key starts to turn.
        let start: TimeInterval
        /// When the leaving key is edge-on and gone, and the arriving key starts to turn in.
        let turnover: TimeInterval
        /// When the arriving key lies flat.
        let end: TimeInterval
    }

    /// How one key turns: when, and about which line through its middle, in the plane of the keys,
    /// as a door turns about its hinge.
    struct KeyTurn: Equatable {
        let timing: KeyTiming
        let axis: CGVector
    }

    /// How fast a wave runs and its keys turn.
    struct Pace: Equatable {
        /// How long the wave takes to reach the last key.
        let spread: TimeInterval
        /// How long a key takes to turn edge-on.
        let flipOutDuration: TimeInterval
        /// How long a key takes to turn in from edge-on.
        let flipInDuration: TimeInterval

        /// How long the whole wave takes.
        var duration: TimeInterval { spread + flipOutDuration + flipInDuration }

        /// When a key the wave reaches after `delay`, as a share of the wave's spread, turns.
        func timing(reachedAfter delay: Double) -> KeyTiming {
            let start = spread * delay
            return KeyTiming(
                start: start,
                turnover: start + flipOutDuration,
                end: start + flipOutDuration + flipInDuration
            )
        }
    }

    /// The pace of the wave that shows a change of typing language.
    static let languageSwitch = Pace(spread: spread, flipOutDuration: flipOutDuration, flipInDuration: flipInDuration)
    /// The pace of the wave that splits or joins the keyboard: a little slower, since its keys
    /// travel as they turn.
    static let split = Pace(spread: 0.14, flipOutDuration: 0.12, flipInDuration: 0.16)

    /// How keys change places with Reduce Motion, where nothing may be seen to move: the keys
    /// fade out where they lie, the keyboard shows empty while they take their new places, and
    /// they fade in there, so the old layout and the new never show together.
    struct FadeThrough: Equatable {
        let fadeOutDuration: TimeInterval
        /// How long the keyboard shows empty.
        let emptyDuration: TimeInterval
        let fadeInDuration: TimeInterval

        var duration: TimeInterval { fadeOutDuration + emptyDuration + fadeInDuration }
        /// When the keys, unseen, take their new places.
        var changeover: TimeInterval { fadeOutDuration + (emptyDuration / 2) }
    }

    /// How the keyboard splits or joins with Reduce Motion, as the system's split keyboard does on
    /// iOS 27.3, measured over twelve switches (`iOS/Docs/ENGINEERING.md`): its keys fade out in
    /// 0.17 to 0.19 seconds, the keyboard is empty for 0.08 to 0.14, and the new keys fade in in
    /// 0.15 to 0.18, the same in both directions.
    static let splitFadeThrough = FadeThrough(fadeOutDuration: 0.18, emptyDuration: 0.12, fadeInDuration: 0.17)

    /// How long the wave takes to reach the last key.
    static let spread: TimeInterval = 0.12
    /// How long a key takes to turn edge-on.
    static let flipOutDuration: TimeInterval = 0.1
    /// How long a key takes to turn in from edge-on.
    static let flipInDuration: TimeInterval = 0.12
    /// How long the whole wave takes.
    static let duration = spread + flipOutDuration + flipInDuration
    /// How long the keys take to crossfade with Reduce Motion.
    static let crossfadeDuration: TimeInterval = 0.2
    /// How much of the wave's delay comes from a key's row, the rest coming from how far across
    /// the keys it is, so lower rows turn a little after the rows above them.
    static let rowLag = 0.15
    /// The axis the keys turn about when the typing language changes: top over bottom.
    static let languageSwitchAxis = CGVector(dx: 1, dy: 0)
    /// The axis the keys turn about when they turn away to show a drawer beneath them, and back
    /// over it: side over side, as a door on its hinge.
    static let drawerAxis = CGVector(dx: 0, dy: 1)
    /// How long the wave takes when its keys only turn away, as over a drawer that opens.
    static let turnAwayDuration = spread + flipOutDuration
    /// How long the wave takes when its keys only turn in, as over a drawer that closes.
    static let turnInDuration = spread + flipInDuration
    /// The most a drag may lean up or down and still tilt the turn that way, in radians: a steeper
    /// drag turns the keys as one leaning this much, so the turn always reads as sideways.
    static let maximumSweepTilt = CGFloat.pi * 35 / 180

    /// How long the wave takes to reach the key centered at `center` in keys spanning `size`, as a
    /// share of the wave's spread: longer the further the wave has to go to reach it.
    static func delay(forKeyAt center: CGPoint, in size: CGSize, direction: Direction) -> Double {
        let across = size.width > 0 ? min(max(center.x / size.width, 0), 1) : 0
        let down = size.height > 0 ? min(max(center.y / size.height, 0), 1) : 0
        let travelled = direction == .leftToRight ? across : 1 - across
        return Double(travelled) * (1 - rowLag) + Double(down) * rowLag
    }

    /// When the key centered at `center` in keys spanning `size` turns: later the further the wave
    /// has to go to reach it.
    static func timing(forKeyAt center: CGPoint, in size: CGSize, direction: Direction) -> KeyTiming {
        languageSwitch.timing(reachedAfter: delay(forKeyAt: center, in: size, direction: direction))
    }

    /// When the key centered at `center` in keys spanning `size` turns in, in a wave whose keys
    /// only turn in: as soon as the wave reaches it, since no key turns away there first.
    static func turnInTiming(forKeyAt center: CGPoint, in size: CGSize, direction: Direction) -> KeyTiming {
        let start = spread * delay(forKeyAt: center, in: size, direction: direction)
        return KeyTiming(start: start, turnover: start, end: start + flipInDuration)
    }

    /// A wave that follows a finger's drag across the keys: it starts where the finger began and
    /// spreads from there along the way the finger moved, the nearest keys turning first, and the
    /// keys it reaches turn over the way the finger moved.
    struct Sweep: Equatable {
        /// Where the finger began.
        let origin: CGPoint
        /// The way the wave runs, one point long: the way the finger moved, leaning up or down no
        /// more than `maximumSweepTilt`.
        let direction: CGVector

        /// The wave following a drag from `origin` by `movement`; a drag with no sideways movement
        /// runs toward the right.
        init(from origin: CGPoint, along movement: CGVector) {
            self.origin = origin
            let tilt = min(
                max(atan2(movement.dy, abs(movement.dx)), -KeyboardKeyFlipWave.maximumSweepTilt),
                KeyboardKeyFlipWave.maximumSweepTilt
            )
            direction = CGVector(dx: movement.dx < 0 ? -cos(tilt) : cos(tilt), dy: sin(tilt))
        }

        /// The axis the wave's keys turn about, across the way it runs, so their faces turn the
        /// way the finger moved.
        var axis: CGVector {
            CGVector(dx: -direction.dy, dy: direction.dx)
        }

        /// How far along the wave's way `point` lies from where the finger began, in points, ahead
        /// of the finger or behind it: the wave spreads both ways from there.
        func distance(to point: CGPoint) -> CGFloat {
            abs(((point.x - origin.x) * direction.dx) + ((point.y - origin.y) * direction.dy))
        }

        /// How the key centered at `center` turns in a wave that goes `reach` points to its last
        /// key: later the further along the wave's way the key lies.
        func turn(forKeyAt center: CGPoint, reach: CGFloat, pace: Pace) -> KeyTurn {
            let travelled = reach > 0 ? min(distance(to: center) / reach, 1) : 0
            return KeyTurn(timing: pace.timing(reachedAfter: Double(travelled)), axis: axis)
        }
    }
}
