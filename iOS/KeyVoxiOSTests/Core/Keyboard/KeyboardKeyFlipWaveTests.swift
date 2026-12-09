import CoreGraphics
import Foundation
import Testing
@testable import KeyVox_iOS

/// The key flip's wave reaches keys in the order it crosses them, the other way round when it goes
/// the other way, lower rows a little after the rows above, and every key lies flat by its end.
struct KeyboardKeyFlipWaveTests {
    private let size = CGSize(width: 400, height: 220)

    private func timing(x: CGFloat, y: CGFloat, _ direction: KeyboardKeyFlipWave.Direction) -> KeyboardKeyFlipWave.KeyTiming {
        KeyboardKeyFlipWave.timing(forKeyAt: CGPoint(x: x, y: y), in: size, direction: direction)
    }

    @Test func theWaveReachesKeysInTheOrderItCrossesThem() {
        #expect(timing(x: 20, y: 20, .leftToRight).start < timing(x: 200, y: 20, .leftToRight).start)
        #expect(timing(x: 200, y: 20, .leftToRight).start < timing(x: 380, y: 20, .leftToRight).start)
        #expect(timing(x: 380, y: 20, .rightToLeft).start < timing(x: 20, y: 20, .rightToLeft).start)
        #expect(abs(timing(x: 20, y: 20, .leftToRight).start - timing(x: size.width - 20, y: 20, .rightToLeft).start) < 0.000_001)
    }

    @Test func lowerRowsTurnAfterTheRowsAboveThem() {
        #expect(timing(x: 200, y: 20, .leftToRight).start < timing(x: 200, y: 200, .leftToRight).start)
    }

    @Test func aKeyLeavesThenTheNewOneArrivesInItsPlace() {
        let key = timing(x: 200, y: 110, .leftToRight)
        #expect(key.start < key.turnover)
        #expect(key.turnover < key.end)
    }

    @Test func everyKeyLiesFlatByTheEndOfTheWave() {
        for direction in [KeyboardKeyFlipWave.Direction.leftToRight, .rightToLeft] {
            for corner in [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)] {
                let key = KeyboardKeyFlipWave.timing(forKeyAt: corner, in: size, direction: direction)
                #expect(key.start >= 0)
                #expect(key.end <= KeyboardKeyFlipWave.duration + 0.000_001)
            }
        }
        #expect(KeyboardKeyFlipWave.timing(forKeyAt: CGPoint(x: -50, y: 500), in: size, direction: .leftToRight).end <= KeyboardKeyFlipWave.duration + 0.000_001)
    }

    @Test func keysTurningInOverADrawerStartAsTheWaveReachesThem() {
        for direction in [KeyboardKeyFlipWave.Direction.leftToRight, .rightToLeft] {
            let nearest = KeyboardKeyFlipWave.turnInTiming(forKeyAt: CGPoint(x: 200, y: 110), in: size, direction: direction)
            #expect(nearest.start == timing(x: 200, y: 110, direction).start)
            #expect(nearest.turnover == nearest.start)
            #expect(nearest.start < nearest.end)
            for corner in [CGPoint.zero, CGPoint(x: size.width, y: size.height)] {
                let key = KeyboardKeyFlipWave.turnInTiming(forKeyAt: corner, in: size, direction: direction)
                #expect(key.end <= KeyboardKeyFlipWave.turnInDuration + 0.000_001)
            }
        }
    }

    @Test func keysTurningAwayOverADrawerAreGoneByTheEndOfTheirWave() {
        for corner in [CGPoint.zero, CGPoint(x: size.width, y: size.height)] {
            #expect(timing(x: corner.x, y: corner.y, .leftToRight).turnover <= KeyboardKeyFlipWave.turnAwayDuration + 0.000_001)
        }
    }

    @Test func theLanguageSwitchKeepsItsPace() {
        let pace = KeyboardKeyFlipWave.languageSwitch
        #expect(pace.duration == KeyboardKeyFlipWave.duration)
        #expect(timing(x: 0, y: 0, .leftToRight) == pace.timing(reachedAfter: 0))
        #expect(timing(x: size.width, y: size.height, .leftToRight) == pace.timing(reachedAfter: 1))
    }

    @Test func aWaveFollowingADragSpreadsFromWhereTheFingerBegan() {
        let pace = KeyboardKeyFlipWave.split
        let sweep = KeyboardKeyFlipWave.Sweep(from: CGPoint(x: 200, y: 100), along: CGVector(dx: -40, dy: 0))
        func start(x: CGFloat) -> TimeInterval {
            sweep.turn(forKeyAt: CGPoint(x: x, y: 100), reach: 200, pace: pace).timing.start
        }
        // The keys nearest the finger turn first, ahead of it and behind it alike.
        #expect(start(x: 200) == 0)
        #expect(start(x: 150) < start(x: 50))
        #expect(start(x: 250) < start(x: 350))
        #expect(abs(start(x: 150) - start(x: 250)) < 0.000_001)
        // Every key lies flat by the end of the wave, however far it is.
        let farthest = sweep.turn(forKeyAt: CGPoint(x: -900, y: 100), reach: 200, pace: pace).timing
        #expect(farthest.end <= pace.duration + 0.000_001)
        #expect(farthest.start < farthest.turnover)
        #expect(farthest.turnover < farthest.end)
    }

    @Test func keysTurnTheWayTheFingerMovedLeaningNoFurtherThanAllowed() {
        // A sideways drag turns the keys about an upright axis, one way for each direction.
        let left = KeyboardKeyFlipWave.Sweep(from: .zero, along: CGVector(dx: -30, dy: 0))
        let right = KeyboardKeyFlipWave.Sweep(from: .zero, along: CGVector(dx: 30, dy: 0))
        #expect(abs(left.axis.dx) < 0.000_001)
        #expect(abs(right.axis.dx) < 0.000_001)
        #expect(left.axis.dy == -right.axis.dy)
        // A diagonal drag leans the turn the same way, and a steep one only as far as allowed.
        let leaning = KeyboardKeyFlipWave.Sweep(from: .zero, along: CGVector(dx: -30, dy: 10))
        #expect(leaning.direction.dx < 0)
        #expect(leaning.direction.dy > 0)
        #expect(abs(atan2(leaning.direction.dy, -leaning.direction.dx) - atan2(10, 30)) < 0.000_001)
        for movement in [CGVector(dx: -1, dy: 50), CGVector(dx: 2, dy: -80), CGVector(dx: 0, dy: 40), CGVector(dx: 0, dy: 0)] {
            let sweep = KeyboardKeyFlipWave.Sweep(from: .zero, along: movement)
            let tilt = atan2(abs(sweep.direction.dy), abs(sweep.direction.dx))
            #expect(tilt <= KeyboardKeyFlipWave.maximumSweepTilt + 0.000_001)
            #expect(abs(hypot(sweep.direction.dx, sweep.direction.dy) - 1) < 0.000_001)
            // The axis lies across the way the wave runs.
            #expect(abs((sweep.axis.dx * sweep.direction.dx) + (sweep.axis.dy * sweep.direction.dy)) < 0.000_001)
        }
    }

    @Test func withReduceMotionTheKeysChangePlacesWhileTheKeyboardShowsEmpty() {
        let fade = KeyboardKeyFlipWave.splitFadeThrough
        #expect(fade.changeover > fade.fadeOutDuration)
        #expect(fade.changeover < fade.fadeOutDuration + fade.emptyDuration)
        #expect(fade.duration == fade.fadeOutDuration + fade.emptyDuration + fade.fadeInDuration)
    }
}
