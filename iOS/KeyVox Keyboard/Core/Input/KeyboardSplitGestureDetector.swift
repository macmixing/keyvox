import CoreGraphics
import Foundation

/// Tells two fingers spreading apart or pinching together across the keys, which splits or joins
/// the keyboard, from two thumbs typing.
///
/// Two fingers are watched from the moment the second lands, as long as it lands soon after the
/// first, since a finger that joins one already holding a key is typing. They make the gesture once
/// both have moved sideways, in opposite directions, more sideways than up or down, far enough
/// that they are most of a key further apart across the keys, or closer: thumbs typing over each other stay on
/// their keys and never travel that far apart or together. A third finger, or a finger lifting,
/// ends the watch.
///
/// Well before that, the two have started the gesture (`hasStarted`): both have moved sideways, in
/// opposite directions, a little way, which thumbs tapping keys do not either. Nothing is decided
/// by it, and the keys only stop showing what a tap would show.
nonisolated struct KeyboardSplitGestureDetector<ID: Hashable> {
    struct Parameters {
        /// How long after the first finger the second may land and still begin the gesture.
        var maximumLandingInterval: TimeInterval = 0.3
        /// How far each finger must move sideways, in key pitches.
        var minimumFingerTravel: CGFloat = 0.3
        /// How much the space between the fingers must change, in key pitches.
        var minimumSeparationChange: CGFloat = 0.9
        /// How far each finger must move sideways to have started the gesture, in key pitches: a
        /// third of what makes it, and many times the couple of pixels a tapping finger drifts.
        var startingFingerTravel: CGFloat = 0.1
    }

    private struct Finger {
        let landingTime: TimeInterval
        /// Where the finger was when the watch began.
        var start: CGPoint
        var location: CGPoint
    }

    var parameters = Parameters()
    private var fingers: [ID: Finger] = [:]
    /// Whether the two fingers down are being watched for the gesture.
    private(set) var isWatching = false {
        didSet {
            if isWatching == false {
                hasStarted = false
            }
        }
    }
    /// Whether the two watched fingers have started moving apart or together, short of making
    /// the gesture; false again once the watch ends.
    private(set) var hasStarted = false
    /// Whether nothing is watched until every finger has lifted, as after the gesture was made.
    private var isSuspended = false

    /// Whether a finger landing at `time` would begin the watch: one finger is down, landed just
    /// before, and nothing has ruled the gesture out.
    func wouldWatch(touchLandingAt time: TimeInterval) -> Bool {
        guard isSuspended == false, fingers.count == 1, let first = fingers.values.first else { return false }
        return time - first.landingTime <= parameters.maximumLandingInterval
    }

    mutating func touchBegan(_ id: ID, at location: CGPoint, time: TimeInterval) {
        let watches = wouldWatch(touchLandingAt: time)
        fingers[id] = Finger(landingTime: time, start: location, location: location)
        isWatching = watches
        guard watches else { return }
        // The watch measures both fingers from where they are as it begins.
        fingers = fingers.mapValues { finger in
            var finger = finger
            finger.start = finger.location
            return finger
        }
    }

    /// Follows a finger to `location` and returns the gesture the two watched fingers have now
    /// made, in keys `pitch` points apart; after it, nothing is watched until every finger lifts.
    mutating func touchMoved(_ id: ID, to location: CGPoint, pitch: CGFloat) -> KeyboardSplitGesture? {
        guard fingers[id] != nil else { return nil }
        fingers[id]?.location = location
        guard isWatching, pitch > 0, fingers.count == 2 else { return nil }
        let pair = Array(fingers.values)
        let travels = pair.map { $0.location.x - $0.start.x }
        guard pair.allSatisfy({ abs($0.location.x - $0.start.x) > abs($0.location.y - $0.start.y) }),
              (travels[0] < 0) != (travels[1] < 0) else {
            return nil
        }
        if travels.allSatisfy({ abs($0) >= parameters.startingFingerTravel * pitch }) {
            hasStarted = true
        }
        guard travels.allSatisfy({ abs($0) >= parameters.minimumFingerTravel * pitch }) else { return nil }
        let separationChange = abs(pair[0].location.x - pair[1].location.x) - abs(pair[0].start.x - pair[1].start.x)
        guard abs(separationChange) >= parameters.minimumSeparationChange * pitch else { return nil }
        // The finger on the left half is the left one where the two are furthest apart: once
        // they have spread, or before they pinched.
        let isSpread = separationChange > 0
        let drags = pair
            .sorted { isSpread ? $0.location.x < $1.location.x : $0.start.x < $1.start.x }
            .map { finger in
                KeyboardSplitGesture.Drag(
                    start: finger.start,
                    movement: CGVector(dx: finger.location.x - finger.start.x, dy: finger.location.y - finger.start.y)
                )
            }
        let gesture = KeyboardSplitGesture(kind: isSpread ? .spread : .pinch, left: drags[0], right: drags[1])
        suspendUntilFingersLift()
        return gesture
    }

    /// Forgets a finger that lifted or was cancelled.
    mutating func touchEnded(_ id: ID) {
        fingers[id] = nil
        isWatching = false
        if fingers.isEmpty {
            isSuspended = false
        }
    }

    /// Watches nothing until every finger has lifted, as when the fingers down turn out to be
    /// doing something else.
    mutating func suspendUntilFingersLift() {
        isWatching = false
        isSuspended = fingers.isEmpty == false
    }

    /// Forgets every finger.
    mutating func reset() {
        fingers.removeAll()
        isWatching = false
        isSuspended = false
    }
}
