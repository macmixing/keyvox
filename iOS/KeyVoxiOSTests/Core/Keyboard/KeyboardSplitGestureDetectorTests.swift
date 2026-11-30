import CoreGraphics
import Foundation
import Testing
@testable import KeyVox_iOS

/// Two fingers moving apart or together across the keys split or join the keyboard; two thumbs
/// typing, however their taps overlap, never do.
struct KeyboardSplitGestureDetectorTests {
    private let pitch: CGFloat = 80

    /// Lands two fingers `interval` apart and moves each by its travel, in key pitches, a little
    /// at a time, returning the gesture made, if any.
    private func gesture(
        leftTravel: CGSize,
        rightTravel: CGSize,
        landingInterval: TimeInterval = 0.05,
        thirdFingerLands: Bool = false
    ) -> KeyboardSplitGesture? {
        var detector = KeyboardSplitGestureDetector<Int>()
        let left = CGPoint(x: 300, y: 100)
        let right = CGPoint(x: 500, y: 100)
        detector.touchBegan(1, at: left, time: 10)
        detector.touchBegan(2, at: right, time: 10 + landingInterval)
        if thirdFingerLands {
            detector.touchBegan(3, at: CGPoint(x: 400, y: 150), time: 10 + landingInterval + 0.01)
        }
        let steps = 20
        var made: KeyboardSplitGesture?
        for step in 1...steps {
            let progress = CGFloat(step) / CGFloat(steps)
            for (id, start, travel) in [(1, left, leftTravel), (2, right, rightTravel)] {
                let location = CGPoint(
                    x: start.x + (travel.width * pitch * progress),
                    y: start.y + (travel.height * pitch * progress)
                )
                if let gesture = detector.touchMoved(id, to: location, pitch: pitch) {
                    #expect(made == nil)
                    made = gesture
                }
            }
        }
        return made
    }

    @Test func fingersMovingApartSplitAndFingersMovingTogetherJoin() {
        #expect(gesture(leftTravel: CGSize(width: -1, height: 0), rightTravel: CGSize(width: 1, height: 0))?.kind == .spread)
        #expect(gesture(leftTravel: CGSize(width: 1, height: 0), rightTravel: CGSize(width: -1, height: 0))?.kind == .pinch)
        #expect(gesture(leftTravel: CGSize(width: -1, height: 0.3), rightTravel: CGSize(width: 1.5, height: -0.4))?.kind == .spread)
    }

    @Test func thumbsTypingOverEachOtherMakeNoGesture() {
        let parameters = KeyboardSplitGestureDetector<Int>.Parameters()
        let wobble = parameters.minimumFingerTravel * 0.9
        // Resting thumbs wobble a little, in any direction.
        #expect(gesture(leftTravel: CGSize(width: -wobble, height: 0), rightTravel: CGSize(width: wobble, height: 0)) == nil)
        #expect(gesture(leftTravel: CGSize(width: wobble, height: 0), rightTravel: CGSize(width: -wobble, height: 0)) == nil)
        // One thumb sliding to another key while the other rests.
        #expect(gesture(leftTravel: .zero, rightTravel: CGSize(width: 2, height: 0)) == nil)
        #expect(gesture(leftTravel: CGSize(width: -2, height: 0), rightTravel: CGSize(width: wobble, height: 0)) == nil)
    }

    @Test func fingersMovingTheSameWayOrUpAndDownMakeNoGesture() {
        #expect(gesture(leftTravel: CGSize(width: 2, height: 0), rightTravel: CGSize(width: 2, height: 0)) == nil)
        #expect(gesture(leftTravel: CGSize(width: -2, height: 0), rightTravel: CGSize(width: -2, height: 0)) == nil)
        #expect(gesture(leftTravel: CGSize(width: -1, height: 2), rightTravel: CGSize(width: 1, height: -2)) == nil)
        #expect(gesture(leftTravel: CGSize(width: 0, height: -2), rightTravel: CGSize(width: 0, height: 2)) == nil)
    }

    @Test func fingersStartingOneAboveTheOtherStillSplitByMovingApart() {
        var detector = KeyboardSplitGestureDetector<Int>()
        detector.touchBegan(1, at: CGPoint(x: 400, y: 40), time: 1)
        detector.touchBegan(2, at: CGPoint(x: 400, y: 160), time: 1)
        #expect(detector.touchMoved(1, to: CGPoint(x: 400 + (pitch * 2), y: 100), pitch: pitch) == nil)
        let gesture = detector.touchMoved(2, to: CGPoint(x: 400 - (pitch * 2), y: 100), pitch: pitch)
        #expect(gesture?.kind == .spread)
        // The finger that ended on the left drags the left half.
        #expect(gesture?.left == .init(start: CGPoint(x: 400, y: 160), movement: CGVector(dx: -pitch * 2, dy: -60)))
        #expect(gesture?.right == .init(start: CGPoint(x: 400, y: 40), movement: CGVector(dx: pitch * 2, dy: 60)))
    }

    @Test func theGestureReportsEachHalfsFingerAndHowItWasDragged() throws {
        let spread = try #require(gesture(leftTravel: CGSize(width: -1, height: 0.25), rightTravel: CGSize(width: 1, height: 0)))
        #expect(spread.left.start == CGPoint(x: 300, y: 100))
        #expect(spread.left.movement.dx < 0)
        #expect(spread.left.movement.dy > 0)
        #expect(spread.right.start == CGPoint(x: 500, y: 100))
        #expect(spread.right.movement.dx > 0)
        // Pinching, the left half's finger is the one that began on the left, moving right.
        let pinch = try #require(gesture(leftTravel: CGSize(width: 1, height: 0), rightTravel: CGSize(width: -1, height: 0)))
        #expect(pinch.left.start == CGPoint(x: 300, y: 100))
        #expect(pinch.left.movement.dx > 0)
        #expect(pinch.right.movement.dx < 0)
    }

    @Test func aFingerJoiningOneAlreadyHoldingAKeyMakesNoGesture() {
        let interval = KeyboardSplitGestureDetector<Int>.Parameters().maximumLandingInterval + 0.05
        #expect(gesture(
            leftTravel: CGSize(width: -1, height: 0),
            rightTravel: CGSize(width: 1, height: 0),
            landingInterval: interval
        ) == nil)
    }

    @Test func aThirdFingerEndsTheWatch() {
        #expect(gesture(
            leftTravel: CGSize(width: -1, height: 0),
            rightTravel: CGSize(width: 1, height: 0),
            thirdFingerLands: true
        ) == nil)
    }

    @Test func theSecondFingerIsWatchedOnlyWhenItLandsSoonAfterTheFirst() {
        var detector = KeyboardSplitGestureDetector<Int>()
        #expect(detector.wouldWatch(touchLandingAt: 1) == false)
        detector.touchBegan(1, at: .zero, time: 1)
        #expect(detector.isWatching == false)
        #expect(detector.wouldWatch(touchLandingAt: 1.1))
        #expect(detector.wouldWatch(touchLandingAt: 1 + detector.parameters.maximumLandingInterval + 0.1) == false)
        detector.touchBegan(2, at: CGPoint(x: 200, y: 0), time: 1.1)
        #expect(detector.isWatching)
        detector.touchEnded(1)
        #expect(detector.isWatching == false)
    }

    @Test func afterTheGestureNothingIsWatchedUntilEveryFingerLifts() {
        var detector = KeyboardSplitGestureDetector<Int>()
        detector.touchBegan(1, at: CGPoint(x: 300, y: 0), time: 1)
        detector.touchBegan(2, at: CGPoint(x: 500, y: 0), time: 1.05)
        _ = detector.touchMoved(1, to: CGPoint(x: 300 - pitch, y: 0), pitch: pitch)
        #expect(detector.touchMoved(2, to: CGPoint(x: 500 + pitch, y: 0), pitch: pitch)?.kind == .spread)
        #expect(detector.touchMoved(1, to: CGPoint(x: 300 + pitch, y: 0), pitch: pitch) == nil)
        #expect(detector.touchMoved(2, to: CGPoint(x: 500 - pitch, y: 0), pitch: pitch) == nil)
        detector.touchEnded(1)
        #expect(detector.wouldWatch(touchLandingAt: 1.1) == false)
        detector.touchEnded(2)
        detector.touchBegan(3, at: .zero, time: 2)
        #expect(detector.wouldWatch(touchLandingAt: 2.05))
    }
}
