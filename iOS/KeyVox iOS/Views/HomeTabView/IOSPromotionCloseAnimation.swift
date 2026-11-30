import SwiftUI

/// How a closed promotion card leaves: it eases down and fades out, then the carousel settles, its
/// neighbor gliding into place and its height easing to the card that remains.
enum IOSPromotionCloseAnimation {
    /// How far the closing card moves down as it fades.
    static let drop: CGFloat = 24
    /// The closing card easing down and fading out; it starts moving the moment the button is let go.
    static let leave = Animation.easeOut(duration: 0.25)
    /// The carousel settling once the card is gone.
    static let settle = Animation.easeInOut(duration: 0.35)
}
