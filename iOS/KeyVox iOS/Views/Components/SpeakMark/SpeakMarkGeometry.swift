import CoreGraphics

/// The Speak mark is drawn on a 100-unit square, which its shapes fit into the space they get.
enum SpeakMarkGeometry {
    static let unitSize: CGFloat = 100

    static func scale(into rect: CGRect) -> CGFloat {
        min(rect.width, rect.height) / unitSize
    }

    static func transform(into rect: CGRect) -> CGAffineTransform {
        let scale = scale(into: rect)
        return CGAffineTransform(
            translationX: rect.midX - unitSize * scale / 2,
            y: rect.midY - unitSize * scale / 2
        )
        .scaledBy(x: scale, y: scale)
    }
}
