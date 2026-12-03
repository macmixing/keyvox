import SwiftUI

/// The voice wave of the Speak mark: one rounded line leaving the speaker. At `amplitude` 1 it is
/// the mark as drawn; other values make its rises and dips taller or shorter around the line it
/// rests on, so it can move with a voice while its ends and thickness stay put.
struct SpeakMarkWaveShape: Shape {
    /// The line down the middle of the mark's wave, measured from the mark's outline.
    private static let centerline: [CGPoint] = [
        CGPoint(x: 57.932, y: 53.018),
        CGPoint(x: 58.253, y: 50.377),
        CGPoint(x: 60.76, y: 34.83),
        CGPoint(x: 63.215, y: 30.145),
        CGPoint(x: 65.868, y: 37.863),
        CGPoint(x: 69.97, y: 60.96),
        CGPoint(x: 72.85, y: 69.663),
        CGPoint(x: 75.817, y: 66.032),
        CGPoint(x: 80.067, y: 49.257),
        CGPoint(x: 82.797, y: 42.608),
        CGPoint(x: 85.578, y: 43.479),
        CGPoint(x: 89.238, y: 51.931),
        CGPoint(x: 89.694, y: 53.018)
    ]
    private static let restingY: CGFloat = 53.018
    private static let lineWidth: CGFloat = 10.584

    var amplitude: CGFloat

    var animatableData: CGFloat {
        get { amplitude }
        set { amplitude = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let points = Self.centerline.map { point in
            CGPoint(x: point.x, y: Self.restingY + (point.y - Self.restingY) * amplitude)
        }

        // A smooth curve through every point, as the mark's own wave runs.
        var line = Path()
        line.move(to: points[0])
        for index in 0..<(points.count - 1) {
            let previous = index > 0 ? points[index - 1] : points[0].reflected(across: points[1])
            let start = points[index]
            let end = points[index + 1]
            let following = index + 2 < points.count
                ? points[index + 2]
                : points[index + 1].reflected(across: points[index])
            line.addCurve(
                to: end,
                control1: CGPoint(x: start.x + (end.x - previous.x) / 6, y: start.y + (end.y - previous.y) / 6),
                control2: CGPoint(x: end.x - (following.x - start.x) / 6, y: end.y - (following.y - start.y) / 6)
            )
        }

        return line
            .strokedPath(StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round, lineJoin: .round))
            .applying(SpeakMarkGeometry.transform(into: rect))
    }
}

private extension CGPoint {
    /// The point as far past this one as `other` is before it.
    func reflected(across other: CGPoint) -> CGPoint {
        CGPoint(x: 2 * x - other.x, y: 2 * y - other.y)
    }
}
