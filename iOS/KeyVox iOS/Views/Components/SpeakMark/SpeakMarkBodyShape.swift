import SwiftUI

/// The speaker of the Speak mark, drawn from the mark's own outline on its 100-unit square.
struct SpeakMarkBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 5, y: 40.59))
        path.addQuadCurve(to: CGPoint(x: 10.881, y: 34.709), control: CGPoint(x: 5, y: 34.709))
        path.addLine(to: CGPoint(x: 17.939, y: 34.709))
        path.addCurve(
            to: CGPoint(x: 43.816, y: 11.184),
            control1: CGPoint(x: 27.349, y: 34.709),
            control2: CGPoint(x: 34.406, y: 17.065)
        )
        path.addQuadCurve(to: CGPoint(x: 48.171, y: 10.269), control: CGPoint(x: 46.702, y: 9.453))
        path.addQuadCurve(to: CGPoint(x: 49.698, y: 14.712), control: CGPoint(x: 49.698, y: 11.117))
        path.addLine(to: CGPoint(x: 49.698, y: 85.288))
        path.addQuadCurve(to: CGPoint(x: 48.171, y: 89.731), control: CGPoint(x: 49.698, y: 88.883))
        path.addQuadCurve(to: CGPoint(x: 43.816, y: 88.816), control: CGPoint(x: 46.702, y: 90.547))
        path.addCurve(
            to: CGPoint(x: 17.939, y: 65.291),
            control1: CGPoint(x: 34.406, y: 82.935),
            control2: CGPoint(x: 27.349, y: 65.291)
        )
        path.addLine(to: CGPoint(x: 10.881, y: 65.291))
        path.addQuadCurve(to: CGPoint(x: 5, y: 59.41), control: CGPoint(x: 5, y: 65.291))
        path.closeSubpath()
        return path.applying(SpeakMarkGeometry.transform(into: rect))
    }
}
