import UIKit

/// Draw the vector at its final size and color so the keyboard never tints a live vector.
enum ClipAssetImage {
    static func render(named name: String, side: CGFloat, color: UIColor, scale: CGFloat) -> UIImage? {
        guard side > 0, let source = UIImage(named: name) else { return nil }
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            source.withRenderingMode(.alwaysOriginal).draw(in: rect)
            color.setFill()
            UIRectFillUsingBlendMode(rect, .sourceIn)
        }.withRenderingMode(.alwaysOriginal)
    }
}
