import UIKit

/// A swipe toward a clip's leading side slides it aside to show an action beside it, as a row in a
/// list does, in a drawer that has one (`swipeAction`), as the app's Clips drawer has Delete.
/// Letting go past half of the action keeps it shown; a tap on the clip then slides it back, and
/// a swipe on another clip, or a long press, slides it back too, so one clip shows it at a time.
/// VoiceOver offers the action on every clip.
extension KeyboardClipsDrawerView {
    /// What a swipe shows: a button with `systemImage` in `color`, which hands the clip to
    /// `onAction`; `title` is its name for VoiceOver.
    struct SwipeAction {
        let title: String
        let systemImage: String
        let color: UIColor
        let onAction: (UUID) -> Void
    }

    private static let actionWidth: CGFloat = 74
    private static let actionGap: CGFloat = 6
    private static let swipeAnimation = (duration: TimeInterval(0.3), damping: CGFloat(1))

    private static var openReveal: CGFloat { actionWidth + actionGap }

    func configureSwipe() {
        guard swipeAction != nil, swipeRecognizer.view == nil else { return }
        swipeRecognizer.delegate = self
        scrollView.addGestureRecognizer(swipeRecognizer)
        scrollView.panGestureRecognizer.require(toFail: swipeRecognizer)
        swipeActionButton.isHidden = true
        swipeActionButton.clipsToBounds = true
        swipeActionButton.layer.cornerRadius = KeyboardStyle.keyCornerRadius
        swipeActionButton.addTarget(self, action: #selector(handleSwipeAction), for: .touchUpInside)
        scrollView.insertSubview(swipeActionButton, at: 0)
    }

    /// Slides the clip shown aside back into its place.
    func closeSwipe(animated: Bool) {
        guard swipe != nil else { return }
        swipe = nil
        guard animated else {
            setNeedsLayout()
            return
        }
        animateSwipe { self.layoutTiles() }
    }

    /// Moves the clip shown aside by how far it has slid, and the action into the room it leaves.
    func layoutSwipe(_ layout: KeyboardClipsDrawerLayout) {
        guard let swipe,
              let tile = allTiles.first(where: { $0.model.clipID == swipe.clipID }),
              let resting = frame(of: tile)
        else {
            swipeActionButton.isHidden = true
            return
        }
        let shift = layout.isRightToLeft ? swipe.reveal : -swipe.reveal
        place(tile, in: resting.offsetBy(dx: shift, dy: 0))
        let width = max(swipe.reveal - Self.actionGap, 0)
        swipeActionButton.isHidden = width == 0
        swipeActionButton.frame = CGRect(
            x: layout.isRightToLeft ? resting.minX : resting.maxX - width,
            y: resting.minY,
            width: width,
            height: resting.height
        )
    }

    @objc
    func handleSwipe(_ recognizer: UIPanGestureRecognizer) {
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        // How far the finger has gone toward the leading side.
        let translation = recognizer.translation(in: scrollView).x * (isRightToLeft ? 1 : -1)
        switch recognizer.state {
        case .began:
            let point = recognizer.location(in: scrollView)
            guard let place = tilePlace(at: point), let clipID = tiles[place.section][place.index].model.clipID else {
                return
            }
            if swipe?.clipID != clipID {
                closeSwipe(animated: true)
                swipe = Swipe(clipID: clipID, reveal: 0)
            }
            recognizer.setTranslation(
                CGPoint(x: (swipe?.reveal ?? 0) * (isRightToLeft ? 1 : -1), y: 0),
                in: scrollView
            )
            styleSwipeAction()
        case .changed:
            swipe?.reveal = min(max(translation, 0), Self.openReveal)
            layoutTiles()
        case .ended, .cancelled, .failed:
            guard var swipe else { return }
            let opens = recognizer.state == .ended && translation > Self.openReveal / 2
            swipe.reveal = opens ? Self.openReveal : 0
            self.swipe = opens ? swipe : nil
            animateSwipe { self.layoutTiles() }
        default:
            break
        }
    }

    @objc
    private func handleSwipeAction() {
        guard let clipID = swipe?.clipID else { return }
        closeSwipe(animated: true)
        swipeAction?.onAction(clipID)
    }

    private func styleSwipeAction() {
        guard let swipeAction else { return }
        swipeActionButton.backgroundColor = swipeAction.color
        swipeActionButton.tintColor = .white
        swipeActionButton.setImage(
            UIImage(
                systemName: swipeAction.systemImage,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: ClipRowLook.starSize, weight: .medium)
            ),
            for: .normal
        )
        swipeActionButton.isAccessibilityElement = false
    }

    private func animateSwipe(_ changes: @escaping () -> Void) {
        UIView.animate(
            withDuration: Self.swipeAnimation.duration,
            delay: 0,
            usingSpringWithDamping: Self.swipeAnimation.damping,
            initialSpringVelocity: 0,
            options: [.beginFromCurrentState, .allowUserInteraction],
            animations: changes
        )
    }
}

extension KeyboardClipsDrawerView: UIGestureRecognizerDelegate {
    /// A swipe starts only sideways, on a clip, with nothing lifted or grown.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === swipeRecognizer else {
            return super.gestureRecognizerShouldBegin(recognizer)
        }
        guard lift == nil, grownTile == nil else { return false }
        let velocity = swipeRecognizer.velocity(in: scrollView)
        guard abs(velocity.x) > abs(velocity.y) else { return false }
        let point = swipeRecognizer.location(in: scrollView)
        guard let place = tilePlace(at: point) else { return false }
        return tiles[place.section][place.index].model.clipID != nil
    }
}
