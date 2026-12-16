import SwiftUI

/// Give the toolbar the final image size even before it lays out the button label.
enum HomeToolbarIcon {
    static let scratch = image(named: "keyvox-scratch-mark", side: 25)
    static let session = image(named: "keyvox-circle", side: 28)

    private static func image(named name: String, side: CGFloat) -> Image {
        let size = CGSize(width: side, height: side)
        return Image(size: size) { context in
            var image = context.resolve(Image(name))
            image.shading = .color(.white)
            context.draw(image, in: CGRect(origin: .zero, size: size))
        }
    }
}
