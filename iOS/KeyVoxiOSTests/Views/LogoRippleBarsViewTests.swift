import Testing
import UIKit
@testable import KeyVox_iOS

@MainActor
struct LogoRippleBarsViewTests {
    private final class Clock {
        var time: CFTimeInterval = 100
    }

    private func makeBars(clock: Clock = Clock()) -> LogoRippleBarsView {
        let bars = LogoRippleBarsView(now: { clock.time })
        bars.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        return bars
    }

    @Test func ripplesOnlyInAWindow() {
        let bars = makeBars()
        bars.layoutIfNeeded()
        #expect(bars.isRippling == false)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.addSubview(bars)
        window.layoutIfNeeded()
        #expect(bars.isRippling)

        bars.removeFromSuperview()
        #expect(bars.isRippling == false)

        window.addSubview(bars)
        #expect(bars.isRippling)
    }

    @Test func stopsWhileCoveredAndResumesOnce() {
        let bars = makeBars()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.addSubview(bars)
        window.layoutIfNeeded()

        bars.isCovered = true
        #expect(bars.isRippling == false)

        // Moving between windows under a cover must not start it again.
        bars.removeFromSuperview()
        window.addSubview(bars)
        #expect(bars.isRippling == false)

        bars.isCovered = false
        #expect(bars.isRippling)
        #expect(bars.layer.sublayers?.allSatisfy { $0.animationKeys()?.count == 1 } == true)
    }

    @Test func continuesFromTheHeldPose() throws {
        let clock = Clock()
        let bars = makeBars(clock: clock)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.addSubview(bars)
        window.layoutIfNeeded()
        let firstPose = heights(of: bars)

        clock.time += 0.3
        bars.isCovered = true
        let heldPose = heights(of: bars)
        #expect(heldPose != firstPose)

        // Time spent covered does not count, and the ripple opens on the pose it was held at.
        clock.time += 5.2
        bars.isCovered = false
        #expect(try openingPose(of: bars) == heldPose)

        bars.isCovered = true
        #expect(heights(of: bars) == heldPose)

        // The same holds when the bars leave their window and come back.
        bars.isCovered = false
        clock.time += 0.2
        bars.removeFromSuperview()
        let secondHeldPose = heights(of: bars)
        #expect(secondHeldPose != heldPose)
        clock.time += 5.2
        window.addSubview(bars)
        #expect(try openingPose(of: bars) == secondHeldPose)
    }

    @Test func holdsStillWhileScrolling() {
        let bars = makeBars()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.addSubview(bars)
        window.layoutIfNeeded()
        #expect(bars.isRippling)

        var ripplesWhileScrolling: Bool?
        RunLoop.main.perform(inModes: [.tracking]) {
            ripplesWhileScrolling = bars.isRippling
        }
        RunLoop.main.run(mode: .tracking, before: .distantPast)

        #expect(ripplesWhileScrolling == false)
        #expect(bars.isRippling)
    }

    private func heights(of bars: LogoRippleBarsView) -> [CGFloat] {
        (bars.layer.sublayers ?? []).map(\.bounds.height)
    }

    /// The heights the running ripple shows first.
    private func openingPose(of bars: LogoRippleBarsView) throws -> [CGFloat] {
        try (bars.layer.sublayers ?? []).map { bar in
            let key = try #require(bar.animationKeys()?.first)
            let ripple = try #require(bar.animation(forKey: key) as? CAKeyframeAnimation)
            let values = try #require(ripple.values as? [CGFloat])
            return values[Int(ripple.timeOffset / ripple.duration * Double(values.count))]
        }
    }
}
