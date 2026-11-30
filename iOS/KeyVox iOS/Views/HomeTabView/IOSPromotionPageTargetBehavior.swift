import SwiftUI

/// Pages one card at a time and reports where a released swipe will settle, so the carousel can
/// size to that card before the scroll finishes. It lines the swipe up with a card as
/// `.viewAligned` does and keeps it within one card of where the swipe began.
struct IOSPromotionPageTargetBehavior: ScrollTargetBehavior {
    /// The space between neighboring cards.
    let spacing: CGFloat
    /// Receives the index of the card a released swipe settles on.
    let onSettleTarget: (Int) -> Void

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        ViewAlignedScrollTargetBehavior().updateTarget(&target, context: context)
        let stride = context.containerSize.width + spacing
        guard stride > 0 else { return }
        let startIndex = (context.originalTarget.rect.minX / stride).rounded()
        let index = min(max((target.rect.minX / stride).rounded(), startIndex - 1), startIndex + 1)
        target.rect.origin.x = index * stride
        let settleIndex = Int(index)
        // Reported after the scroll view finishes deciding, since this runs while it lays out the scroll.
        DispatchQueue.main.async { onSettleTarget(settleIndex) }
    }
}
