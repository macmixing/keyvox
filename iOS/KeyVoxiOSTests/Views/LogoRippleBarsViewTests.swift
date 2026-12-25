import Testing
import UIKit
@testable import KeyVox_iOS

@MainActor
struct LogoRippleBarsViewTests {
    private func makeBars() -> LogoRippleBarsView {
        let bars = LogoRippleBarsView()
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
}
