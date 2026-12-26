import AppKit
import SwiftUI
import XCTest
@testable import KeyVox

@MainActor
final class WaveBarsViewTests: XCTestCase {
    func testBarsStayOnWholePixelsWhenTheDisplayScaleChanges() {
        let window = ScaledWindow(scale: 2)
        let view = makeView()
        window.contentView?.addSubview(view)

        for scale in [CGFloat(2), 1] {
            window.scale = scale
            view.viewDidChangeBackingProperties()
            for _ in 0..<20 {
                view.advance()
                let edges = barLayers(of: view).map(\.frame).flatMap { [$0.minX, $0.maxX, $0.minY, $0.maxY] }
                XCTAssertFalse(edges.isEmpty)
                for edge in edges {
                    XCTAssertEqual(edge * scale, (edge * scale).rounded(), accuracy: 0.0001)
                }
            }
        }
    }

    func testBarsMoveOnlyWhileInAWindow() {
        let window = ScaledWindow(scale: 2)
        let view = makeView()
        window.contentView?.addSubview(view)

        let heightsWhenAdded = heights(of: view)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        let heightsWhenRemoved = heights(of: view)
        XCTAssertNotEqual(heightsWhenRemoved, heightsWhenAdded)

        view.removeFromSuperview()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        XCTAssertEqual(heights(of: view), heightsWhenRemoved)
    }

    func testDoesNotInterceptClicks() {
        let view = makeView()

        XCTAssertNil(view.hitTest(NSPoint(x: view.bounds.midX, y: view.bounds.midY)))
    }

    private func makeView() -> WaveBarsNSView {
        let view = WaveBarsNSView(
            style: WaveBarsView.Style(
                barWidth: 3.6,
                spacing: 2.9,
                cornerRadius: 2,
                gradient: [.black, .white],
                glowColor: .black,
                glowRadius: 2
            ),
            wave: WaveBarsView.Wave(
                barCount: 3,
                minimumHeight: 6.2,
                heightRange: 20,
                phaseOffsetPerBar: 0.8,
                phaseStep: 0.1,
                phaseWrapPeriod: .pi * 2,
                stepInterval: 0.01
            ),
            center: CGPoint(x: 20.3, y: 20.6)
        )
        view.frame = NSRect(x: 0, y: 0, width: 40, height: 40)
        return view
    }

    private func barLayers(of view: NSView) -> [CALayer] {
        view.layer?.sublayers ?? []
    }

    private func heights(of view: NSView) -> [CGFloat] {
        barLayers(of: view).map(\.frame.height)
    }
}

private final class ScaledWindow: NSWindow {
    var scale: CGFloat

    init(scale: CGFloat) {
        self.scale = scale
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 40, height: 40),
            styleMask: [.borderless],
            backing: .buffered,
            defer: true
        )
        isReleasedWhenClosed = false
    }

    override var backingScaleFactor: CGFloat { scale }
}
